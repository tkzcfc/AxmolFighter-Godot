"""Mac editor game process: PERF_SECONDS=60 PERF_TIMEOUT=110 python3 -B tools/perf/run.py"""
import csv
import math
import os
from pathlib import Path
import shutil
import statistics
import subprocess
import tempfile
import time

tools = Path(__file__).resolve().parent
project = tools.parents[1]
volume = Path('/Volumes/Alice')
base = volume / 'OpencodeTmp'
if not (volume.is_mount() and base.resolve() == base and base.is_dir() and
        base.stat().st_dev == volume.stat().st_dev and os.access(base, os.W_OK) and
        project != base and project not in base.parents):
    raise SystemExit('Expected a writable workspace on the mounted Alice volume.')
editor = Path(os.getenv('GODOT_APP', '/Applications/Godot.app')).resolve()
if not os.access(editor/'Contents/MacOS/Godot', os.X_OK):
    raise SystemExit('Set GODOT_APP to the Godot 4.8 application bundle.')
seconds = float(os.getenv('PERF_SECONDS', '60'))
timeout = float(os.getenv('PERF_TIMEOUT', str(seconds + 45)))
if not (0 < seconds < math.inf and 0 < timeout < math.inf):
    raise SystemExit('Invalid duration or timeout.')
work = Path(tempfile.mkdtemp(dir=base, prefix='godot-perf.'))
os.chdir(work)
home = work/'home'
home.mkdir()
os.environ.update(TMPDIR=str(work), TMP=str(work), TEMP=str(work), HOME=str(home),
                  CFFIXED_USER_HOME=str(home))
dest = work/'logs'
dest.mkdir()
print('Logs:', dest, flush=True)
subprocess.run(['/usr/bin/ditto', editor, 'Godot.app'], check=True)
Path('_sc_').touch()
shutil.copyfile(tools/'route.gd', 'route.gd')
exclude = ['.*', 'art_source/', 'docs/', 'tests/', 'tools/', 'build/', 'private/', 'secrets/',
           '*.app', '*.cfg', '*.pck', '*.key', '*.pem', '*.p12', '*.pfx']
subprocess.run(['/usr/bin/rsync', '-rt', *['--exclude='+item for item in exclude],
                str(project)+'/', 'project/'], check=True)
godot = ['./Godot.app/Contents/MacOS/Godot', '--path', 'project']
with (dest/'import.log').open('w') as log:
    imported = subprocess.run(godot + ['--headless', '--import'], stdout=log,
                              stderr=subprocess.STDOUT, timeout=180)
if imported.returncode or 'ERROR:' in (dest/'import.log').read_text():
    raise SystemExit('Project import failed; see import.log.')

frames = dest/'frames.csv'
os.environ.update(PERF_SECONDS=str(seconds), PERF_CSV=str(frames))
cmd = godot + ['--script', str(work/'route.gd')]
start = time.monotonic()
rss = []
with (dest/'godot.log').open('w') as log, (dest/'rss.csv').open('w') as mem:
    print('since_launch_s,rss_kib', file=mem)
    proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT)
    try:
        while proc.poll() is None:
            elapsed = time.monotonic() - start
            if elapsed >= timeout:
                raise SystemExit(f'Timeout after {timeout:g} s.')
            value = subprocess.run(['/bin/ps','-o','rss=','-p',str(proc.pid)],
                                   capture_output=True, text=True, timeout=2).stdout.strip()
            if value.isdigit() and int(value):
                rss.append(int(value)/1024)
                print(f'{elapsed:.3f},{value}', file=mem, flush=True)
            try:
                proc.wait(timeout=min(1, timeout-elapsed))
            except subprocess.TimeoutExpired:
                pass
    finally:
        if proc.poll() is None:
            proc.kill()
            proc.wait()

text = (dest/'godot.log').read_text()
print(text, end='')
if (proc.returncode or any(marker in text for marker in ('ERROR:', 'FAIL:', 'leaked')) or
        'COMPLETE cycles=' not in text or not rss):
    raise SystemExit('Missing completion, RSS or engine error; see godot.log.')
with frames.open() as f:
    rows = list(csv.DictReader(f))
phases = ['town','wardrobe','approach','enter','battle','settlement','return']
if set(r['phase'] for r in rows) != set(phases) or int(rows[-1]['elapsed_us']) < seconds * 1e6:
    raise SystemExit('Incomplete route or measurement.')
lines = []
for phase in ['all', *phases]:
    group = [r for r in rows if phase == 'all' or r['phase'] == phase]
    ms = sorted(int(r['frame_us'])/1000 for r in group)
    n = len(ms)
    line = (f'{phase}: n={n} seconds={sum(ms)/1000:.3f} fps={1000*n/sum(ms):.2f} '
            f'p50_ms={statistics.median(ms):.3f} p95_ms={ms[math.ceil(.95*n)-1]:.3f} max_ms={ms[-1]:.3f}')
    for key in ('draw_calls','primitives'):
        counts = [int(r[key]) for r in group]
        line += f' {key}_median/max={statistics.median(counts):g}/{max(counts)}'
    lines.append(line)
switches = [int(r['switch_us']) for r in rows if int(r['switch_us'])]
if not len(switches) == 2*sum(r['phase']=='return' for r in rows) == 2*sum(r['phase']=='enter' for r in rows):
    raise SystemExit('Unpaired stage transitions.')
worst = max(rows, key=lambda r: int(r['switch_us']))
lines += [f'cycles={len(switches)//2} switches={len(switches)} worst_command_to_post_draw_ms={max(switches)/1000:.3f} '
          f"phase={worst['phase']} at_s={int(worst['elapsed_us'])/1e6:.3f}",
          f'RSS_MiB samples={len(rss)} median={statistics.median(rss):.1f} max={max(rss):.1f} last={rss[-1]:.1f}']
summary = '\n'.join(lines) + '\n'
(dest/'summary.txt').write_text(summary)
print(summary, end='')
