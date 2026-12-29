"""Shared head and two removable cuts. Millimetres: screen right, above 1.82 m, forward."""
from functools import lru_cache
from math import cos, exp, pi, sin, tau

from mathutils import Vector


def _world(u, h, x):
    return x * .001, 1.82 + h * .001, -u * .001


def _unit(t):
    return max(0, min(1, t))


def _mix(a, b, t):
    t = _unit(t)
    return bytes(round(i + (j-i)*t) for i, j in zip(bytes.fromhex(a), bytes.fromhex(b))).hex()


def _curve(keys, height):
    # Nonuniform Hermite spline for the profile, pen widths and hair guides.
    i = next((i for i in range(len(keys)-1) if height <= keys[i+1][0]), len(keys)-2)
    a, b = keys[i:i+2]
    left, right = keys[max(0, i-1)], keys[min(i+2, len(keys)-1)]
    span = b[0]-a[0]
    t = _unit((height-a[0])/span)
    p = span*t*(1-t)**2/(b[0]-left[0])
    q = span*t*t*(t-1)/(right[0]-a[0])
    return tuple(x + (y-x)*t*t*(3-2*t) + (y-l)*p + (r-x)*q
                 for l, x, y, r in zip(left[1:], a[1:], b[1:], right[1:]))


def _paint(surface, rows, colors, closed=False, outline=0):
    def sample(t, u):
        return colors[round(t*(len(rows)-1))][round(u*(len(rows[0])-1))]
    surface(rows, sample, closed, outline=outline)


# Height, half breadth, front, ear plane, back, nose relief and its falloff.
# The chin starts well ahead of the neck; the mandible turns back under the ears.
_SECTIONS = [
    (1,  3, 106, 101,  97,  0, 12), (4, 14, 115,  96,  77,  0, 12),
    (12, 29, 122,  85,  48,  0, 12), (24, 46, 124,  67,   8,  0, 12),
    (34, 59, 125,  49, -27,  0, 12), (42, 68, 127,  34, -56,  0, 12),
    (53, 78, 128,  21, -81,  0, 12), (63, 86, 128,  15, -95,  0, 12),
    (70, 91, 129,  12,-102,  4, 12), (77, 94, 129,   9,-109,  8, 12),
    (83, 97, 129,   8,-114,  9, 12), (94,101, 129,   6,-120,  7, 12),
    (108,106,128,   2,-128,  5, 12), (129,111,126,   0,-139,  2, 12),
    (148,114,128,  -2,-145,  2, 14), (170,116,131,  -3,-149,  0, 16),
    (205,118,130,  -5,-150,  0, 16), (250,113,117,  -7,-138,  0, 16),
    (287, 94, 94,  -8,-117,  0, 16), (321, 61, 56, -10, -76,  0, 16),
    (337, 11,  1, -10, -22,  0, 16),
]


@lru_cache(maxsize=1024)
def _section(h):
    return _curve(_SECTIONS, h)


def _face(u, h):
    width, front, temple, _, bridge, radius = _section(h)
    cheek = max(0, 1-(u/width)**2)**.4
    socket = exp(-((abs(u)-46)/33)**2 - ((h-133)/21)**2)
    nose = bridge*exp(-(u/radius)**2) + 5.4*exp(-(u/10)**2-((h-79)/11)**2)
    return temple + (front-temple)*cheek + nose - 6*socket


def _mouth(u, h, x, tint):
    # Bend the existing rings around the closure. The ink is part of the lip
    # valley, so it follows the return into the cheek even in full profile.
    spread = exp(-(u/19)**2)
    corner = exp(-((abs(u)-26)/12)**2)
    closure = exp(-((h-42)/8)**2)
    roll = (3.3*exp(-((h-48)/6)**2) + 2.8*exp(-((h-36)/5)**2)
            - 1.2*exp(-((h-42)/2.8)**2) - 1.1*exp(-((h-28)/5)**2))
    x += spread*roll - 3.8*corner*closure
    if h == 42:
        ink = _mix('693b38', 'cb907a', exp(-(u/5)**2))
        tint = _mix(tint, ink, _unit((27-abs(u))/6))
    else:
        tint = _mix(tint, 'f0ad90', spread*(.44*closure + .72*exp(-((h-31)/3)**2)))
    h += closure*(1.25*spread + 2*exp(-((u+22)/8)**2) - .25*corner)
    return h, x, tint


def _sculpt(surface):
    rows, colors = [], []
    for h in sorted({k[0] for k in _SECTIONS} | set(range(4, 168, 4)) | set(range(170, 331, 10))):
        w, _, side, back, _, _ = _section(h)
        row, tones = [], []
        # Denser front arc for the bridge and the small lip roll.
        for i in range(-40, 72):
            t = pi*i/80 if i < 40 else pi*(.5+(i-40)/32)
            u = w*sin(t)
            x = _face(u, h) if i < 40 else side+(side-back)*cos(t)
            y = h
            tint = _mix('fffde1', 'ffab93', .22*exp(-((abs(u)-73)/30)**2-((h-103)/16)**2))
            tint = _mix(tint, 'ecb19b', max((72-x)/83, (h-182)/62, (10-h)/18))
            if i < 40:
                tint = _mix(tint, 'd88771', .5*exp(-((h-72)/5)**2-(u/8)**2))
                tint = _mix(tint, 'e3a287', .43*exp(-((h-147)/12)**2-((abs(u)-51)/37)**2))
                if 12 < h < 68:
                    y, x, tint = _mouth(u, h, x, tint)
            row.append(_world(u, y, x))
            tones.append(tint)
        rows.append(row[::-1])
        colors.append(tones[::-1])
    _paint(surface, rows, colors, True, .435)


def _ear(surface, s):
    # Helix rolls all the way around to a closed back. A forked antihelix and
    # the tragus stand proud of the concha; a softer, wider roll forms the lobe.
    def point(w, v, relief):
        return _world(s*(111+11*v+10*w+relief), 105+31*v, 8-10*v-18*w+.65*relief)

    rings = [(.1,-18,'c88675'),(.78,-12,'de9e8a'),(1,-5,'dc967f'),(.99,1,'f7bea4'),
             (.87,5,'ffe2bf'),(.72,5,'ffceb0'),(.63,1,'d88976'),(.5,0,'e59c85'),
             (.31,-1,'cf7e6c'),(.03,-2,'bd7766')]
    rows = []
    for scale, relief, _ in rings:
        ring = []
        for j in range(28):
            a = tau*j/28
            v = scale*sin(a)
            w = scale*cos(a)*(1+.17*v)
            ring.append(point(w,v,relief + max(0,-v)*2))
        rows.append(ring)
    surface(rows, [k[2] for k in rings], True)
    for fold in [[(-.12,-.54,.04),(.24,-.27,.17),(.25,.14,.13),(-.19,.44,.01)],
                 [(.22,.04,.07),(.31,.33,.08),(.28,.51,.01)],
                 [(-.48,-.31,.01),(-.36,-.16,.15),(-.48,.11,.01)]]:
        rows = [[point(w+r*f,v,z) for w,v,r in fold]
                for f,z in [(-1,0),(-.3,3),(.32,3.6),(1,0)]]
        surface(rows,['d98b75','f5b295','ffcca7','d88976'])


def _pen(surface, project, keys, color, lift, steps=22):
    # Pressure-controlled ink follows the same relief as its supporting surface.
    rails = [[], [], []]
    for i in range(steps+1):
        u = keys[0][0] + (keys[-1][0]-keys[0][0])*i/steps
        h, r = _curve(keys, u)
        for rail, f in zip(rails, (-1, 0, 1)):
            rail.append(project(u, h+f*r, lift))
    surface(rails, color)


def _features(surface):
    def skin(u, h, lift):
        return _world(u, h, _face(u, h)+lift)

    _pen(surface, skin, [(-6,77,.1),(-3,73,1.05),(0,72,.95),(3,73,.1)], 'bc7864', .38, 12)
    _pen(surface, skin, [(-5,83,.1),(-2,85,1.35),(0,86,.1)], 'fffefa', .32, 8)


_LIDS = [(22,131,130), (32,136,120), (46,142,116), (61,146,116.5),
         (76,147,121), (86,146,131), (90,144,143)]


def expression(surface, region, lids=None, project=None):
    """Tag the original artist's rails, before optional head shape adjustments.

    UV2.x packs a region and a forward correction in mm. UV2.y stores either
    height within the aperture or vertical travel in mm. See ink.gdshader.
    """
    code = ('static', 'white', 'iris', 'upper', 'lower', 'crease', 'brow', 'mouth').index(region)

    def mask(point):
        x, y, z = point
        u, h = abs(z)*1000, (y-1.82)*1000
        forward = 0
        if region == 'mouth':
            # Soft brush at the two lip corners only, on the front arc of the sculpt.
            dy = 1.35*exp(-((u-21)/9)**2-((h-43)/9)**2) if x > 0 else 0
        elif region == 'brow':
            dy = -5.4*_unit((78-u)/56)**1.5
        else:
            top, base = _curve(lids, u)
            gap = max(0, top-base)
            if region in ('white', 'iris'):
                if project and region == 'iris':
                    # A positive gaze moves both irises to portrait right, following the dome.
                    slope = (project(u+.5,h,0)[0]-project(u-.5,h,0)[0])*1000
                    forward = slope * (-3 if z > 0 else 3)
                return ((code+.5+forward/32)/8, _unit((h-base)/max(.1,gap)))
            if region == 'upper':
                dy = -.77*gap
            elif region == 'lower':
                dy = .23*gap
            else:
                dy = -.45*gap
            if project:
                forward = (project(u,h+dy,0)[0]-project(u,h,0)[0])*1000
        assert abs(forward) < 16 and abs(dy) < 64
        return ((code+.5+forward/32)/8, .5+dy/128)

    def emit(rows, *args, **kwargs):
        uv = [[mask(v) for v in row] for row in rows]
        surface(rows, *args, expression_uv=uv, **kwargs)
    return emit


def _eye(surface, s):
    def cornea(u, h, lift):
        dome = _unit(1-((u-55)/35)**2-((h-132)/22)**2)
        return _world(s*u, h, _face(u, h)+lift+2.4*dome)

    # The painted eye and both moving margins use the same aperture.
    def aperture(u):
        return _curve(_LIDS, u)

    _eye_layers(surface, cornea, aperture, s)
    _lid_ink(surface, cornea)
    _brow(expression(surface, 'brow'), cornea)


def _eye_layers(surface, cornea, aperture, s):
    whites = [[] for _ in range(5)]
    for i in range(35):
        u = 22+i*2
        top, base = aperture(u)
        for row, f in zip(whites, (0,.4,.64,.68,1)):
            row.append(cornea(u, base+(top-base)*f, .46))
    expression(surface, 'white', _LIDS)(whites, ['ffefde','fffdf9','fffdf9','cec9d4','807990'])
    surface = expression(surface, 'iris', _LIDS, cornea)

    def lens(center, height, rx, ry, lift, palette, steps=32):
        # Intersect the iris with the lids; a complete disk would spill into the lash.
        rows = [[] for _ in palette]
        for j in range(steps+1):
            a = (j/steps-.5)*3.12
            u = center + rx*sin(a)
            top, bottom = aperture(u)
            lo, hi = max(bottom, height-ry*cos(a)), min(top, height+ry*cos(a))
            for row, (f, _) in zip(rows, palette):
                row.append(cornea(u, lo+(hi-lo)*f, lift))
        surface(rows, [c for _, c in palette])

    lens(52,134,19,18, .86, [(0,'376c72'),(.42,'142d40'),(1,'151627')])
    lens(52,134,16.9,16.7, 1.24, [(0,'76d5ce'),(.18,'9bfff0'),(.42,'2fa3ac'),(.68,'183e58'),(1,'101429')])
    # Broken caustic along the lower iris. Each ray follows the corneal dome.
    for a, length, width in [(-1.13,4,.5),(-.86,6,1.1),(-.67,3,.66),(-.47,5,.9),
                             (-.18,3,.67),(.16,4,.55),(.42,3,1),(.63,5,.65),(.91,4,.6),(1.17,5,1)]:
        rows = []
        for radius, span in [(15-length,.04),(12,width),(15,.05)]:
            rows.append([cornea(52+radius*sin(a)+f*span,134-radius*cos(a),1.56) for f in (-1,1)])
        surface(rows,['247c8e','abfff1','4cbbc0'])
    lens(52,134,7.8,10.8, 1.65, [(0,'236579'),(.16,'133045'),(.5,'0e182e'),(1,'141527')], 20)
    lens(52-s*9,133.5,3.7,2.65, 2.05, [(0,'b3ebff'),(.5,'ffffff'),(1,'ffffff')], 14)
    lens(52-s*4.4,130,1.25,1.1, 2.05, [(0,'8ad9e9'),(1,'f2ffff')], 8)
    lens(52+s*7,122.5,3.15,1.6, 1.95, [(0,'85e6df'),(1,'edfffd')], 10)


def _lid_ink(surface, cornea):
    # Separate strokes for the upper lash, outer corner, lower rim and crease.
    def layer(region):
        return expression(surface, region, _LIDS, cornea)
    _pen(layer('upper'), cornea, [(20,130,.08),(32,136.5,1.85),(52,145,3.05),(72,148,3.85),
                            (85,147,3.75),(90,147,2.3),(94,149,.08)], ['1a1928','24202c','3e2e34'], 2.25)
    _pen(layer('lower'), cornea, [(75,121,.05),(84,129,1.1),(88,137,1.95),(90,145,1.25)], '372732', 1.18)
    _pen(layer('lower'), cornea, [(48,116,.05),(64,117,.65),(78,122,.23)], '9d6b60', .92)
    _pen(layer('crease'), cornea, [(25,139,.08),(45,149,.84),(67,154,.52),(76,154,.06)], 'b37a65', .84)


def _brow(surface, cornea):
    _pen(surface, cornea, [(15,152,.2),(24,154,2.75),(45,161,3.3),(66,166,2.7),
                            (77,165,1.8),(91,159,.08)], ['372732','443236','604740'], .86)
    _pen(surface, cornea, [(18,149,.08),(30,153,.8),(45,159,.12)], '765349', .95, 10)


def _cap(surface, swept):
    # Follow the scalp profile, with an inset return at the hairline. The crown
    # stays closed even if all of the loose locks above it are parted.
    rows, colors = [], []
    for j in range(-2, 24):
        ring, tones = [], []
        for i in range(80):
            a = tau*i/80
            c = cos(a)
            edge = 140+70*c+20*c*c + 12*exp(-(c/.18)**2) - 24*exp(-((c-.37)/.19)**2)
            if swept:
                edge += 7*c*c + 6*sin(9*a) + 2*cos(21*a)
                # Let the short underlayer continue under the split in the quiff.
                edge -= 27*exp(-((sin(a)+.52)/.23)**2)*max(0,c)
            t = max(0,j)/23
            h = edge+(337-edge)*sin(t*pi*.5)
            w, front, side, back, _, _ = _section(h)
            x = (front-side)*c**.8 if c>0 else (side-back)*c
            scale = (.48,.96)[j+2] if j<0 else 1.026+.046*min(j/3,1)
            height = 186 if j == -2 else h + 12*t*t
            ring.append(_world(w*scale*sin(a),height,side+x*scale))
            tones.append(_mix('302a33','5d504c',_unit((h-156)/140)*_unit((j+1)/4)))
        rows.append(ring[::-1])
        colors.append(tones[::-1])
    _paint(surface, rows, colors, True)


# Each row starts with the position of the brush highlight along the guide.
# Zero is a recessed lock. Knots are (lateral, height, forward, half-width).
_FRINGE = [
    # Dark returns at the hairline; the longest point falls between the eyes.
    (0, (37,328,66,13),(86,277,109,41),(98,211,112,27),(89,157,101,.4)),
    (0, (30,329,76,18),(58,282,128,48),(61,221,137,38),(41,176,138,21),(18,154,136,.4)),
    (0, (14,336,72,15),(-6,277,139,59),(-35,210,146,47),(-75,160,113,.4)),
    (0, (-15,330,66,14),(-68,272,117,42),(-99,201,111,38),(-117,144,72,.4)),
    # A long diagonal with staggered splits and two short counter-curves.
    (.44, (33,336,78,11),(80,299,119,29),(96,245,132,29),(89,193,130,20),(66,160,122,.4)),
    (.37, (33,341,76,16),(64,305,132,32),(74,251,152,33),(53,196,154,24),(5,142,141,.3)),
    (.55, (31,342,74,10),(42,308,134,32),(33,244,163,38),(3,190,161,23),(-40,154,139,.3)),
    (.46, (28,341,76,14),(10,309,137,35),(-24,249,165,40),(-51,202,155,25),(-100,159,113,.3)),
    (.42, (22,344,71,14),(-36,312,120,38),(-77,252,141,37),(-104,206,117,24),(-142,174,68,.4)),
    (.52, (2,343,66,12),(-68,309,99,33),(-113,258,99,35),(-156,208,55,.4)),
    (.36, (26,325,109,4),(-4,277,167,10),(-32,227,176,12),(-64,192,157,8),(-91,178,133,.3)),
    (.53, (62,301,125,4),(80,260,156,8),(74,211,162,8),(46,170,151,.3)),
    (.51, (-11,331,96,4),(-55,295,141,12),(-91,245,147,9),(-129,215,115,.3)),
    (0, (29,244,160,6),(28,202,163,10),(11,168,153,7),(-10,146,141,.3)),
    (0, (-24,231,160,4),(-55,185,152,7),(-81,160,124,.3)),
    (0, (90,237,129,4),(103,200,120,9),(102,171,99,6),(96,147,86,.3)),
]

_CROWN = [
    (.52, (32,332,61,14),(-8,352,76,32),(-75,326,84,37),(-120,278,84,27),(-151,251,62,.3)),
    (.47, (28,341,61,9),(-29,361,48,28),(-93,336,47,34),(-154,289,18,.3)),
    (.37, (22,346,43,7),(-26,365,11,28),(-82,336,-14,37),(-138,291,-37,.3)),
    (.48, (22,344,38,8),(-17,359,-28,31),(-61,337,-77,42),(-113,283,-112,.3)),
    (.42, (26,344,54,12),(19,363,-19,39),(6,351,-86,35),(-29,302,-155,.3)),
    (.5, (28,341,45,11),(54,352,-14,39),(80,323,-73,37),(98,257,-131,.3)),
    (.41, (30,344,54,7),(75,340,2,29),(119,303,-37,36),(153,251,-60,.3)),
    (.43, (27,341,63,10),(78,332,66,25),(124,299,54,21),(162,279,30,.3)),
    (.39, (31,338,71,9),(80,319,95,22),(121,279,89,23),(146,252,68,.3)),
    (.49, (23,341,45,7),(4,366,32,16),(-34,378,18,10),(-66,377,7,.3)),
    (.56, (24,346,44,6),(38,368,32,12),(34,385,21,7),(16,399,17,.3)),
    (.59, (16,345,56,4),(-37,356,83,8),(-89,328,103,6),(-126,304,90,.3)),
    (.46, (65,319,70,6),(108,311,65,10),(138,295,53,6),(158,294,39,.3)),
]

# The second cut opens over the brow. The main arc turns behind the ear;
# only the small loose hook breaks the sweep, curling back towards the part.
_SWEEP = [
    (0, (-64,218,94,16),(-23,244,130,43),(38,239,133,39),(87,215,108,36),(111,159,73,.3)),
    (0, (-58,236,96,10),(-18,284,131,52),(61,278,130,48),(111,222,98,41),(129,156,33,.4)),
    (.44, (-59,232,102,10),(-7,259,153,29),(56,250,153,34),(107,212,119,27),(138,162,70,.3)),
    (.5, (-63,244,107,11),(-20,296,149,35),(58,291,151,45),(115,242,108,34),(152,210,26,.3)),
    (.4, (-61,249,104,13),(-24,330,122,40),(57,329,122,43),(123,274,89,45),(157,230,-9,.3)),
    (.47, (-60,263,84,12),(-22,349,82,39),(62,361,69,49),(126,308,24,39),(157,267,-61,.3)),
    (.53, (-61,283,59,8),(-29,356,32,38),(42,372,5,46),(114,322,-52,44),(139,265,-112,.3)),
    (.39, (-60,297,34,11),(-36,348,-32,41),(29,357,-74,48),(88,316,-109,34),(111,247,-148,.3)),
    (.5, (-54,321,3,13),(-29,345,-69,31),(20,331,-117,39),(64,268,-169,.3)),
    (.5, (-59,238,114,6),(-22,244,155,16),(31,223,166,19),(46,198,156,11),(32,167,139,.3)),
    (0, (-42,242,125,9),(18,238,153,20),(60,206,153,15),(68,179,131,.3)),
    (.48, (-55,235,107,7),(-43,216,135,11),(-15,207,147,7),(11,202,146,.3)),
    (.52, (-52,264,126,4),(-21,302,155,11),(32,310,158,13),(90,289,135,.3)),
    (.41, (-59,250,107,5),(-23,270,160,9),(32,264,168,10),(86,237,148,.3)),
    (.38, (-52,288,99,6),(-35,338,121,17),(13,360,112,17),(80,341,106,.3)),
    (.45, (-55,302,60,4),(-25,365,77,13),(21,385,59,9),(68,383,31,.3)),
    (.53, (-41,338,49,8),(8,375,35,19),(75,362,-8,18),(127,329,-35,.3)),
    (.5, (53,309,130,6),(103,286,125,16),(139,243,91,13),(161,220,58,.3)),
    (0, (-55,220,104,12),(-78,212,117,29),(-102,180,90,26),(-113,136,47,.3)),
    (.39, (-57,224,108,8),(-85,244,122,29),(-111,214,100,31),(-133,169,33,.3)),
    (.4, (-60,244,106,8),(-93,277,111,28),(-128,242,81,35),(-150,191,10,.3)),
    (.44, (-60,255,95,9),(-87,305,87,32),(-128,276,41,39),(-162,224,-19,.3)),
    (.56, (-61,272,72,8),(-79,329,55,32),(-127,292,-9,37),(-151,223,-99,.3)),
    (.41, (-57,291,57,7),(-69,341,3,31),(-107,311,-66,39),(-130,246,-135,.3)),
    (.5, (-53,301,35,8),(-49,342,-36,28),(-77,322,-102,43),(-94,251,-153,.3)),
    (.44, (-55,237,110,4),(-63,214,130,13),(-76,198,125,8),(-96,181,101,.3)),
    (.5, (-59,252,106,6),(-93,266,127,12),(-129,235,102,12),(-154,211,53,.3)),
    (.56, (-55,292,68,6),(-80,336,52,11),(-112,318,1,10),(-134,305,-36,.3)),
]

_TEMPLES = [
    (0, (99,264,46,14),(119,203,57,41),(116,151,47,28),(109,117,32,.4)),
    (0, (100,281,-6,19),(127,204,-16,41),(121,146,-29,35),(104,79,-51,.4)),
    (0, (83,295,-43,17),(116,230,-86,48),(114,151,-92,44),(105,98,-86,31),(82,62,-87,.4)),
    (.47, (87,294,59,18),(112,237,85,33),(123,176,75,22),(111,122,62,12),(105,84,52,.4)),
    (0, (111,208,70,9),(116,159,71,12),(105,124,71,8),(98,105,67,.3)),
    (.43, (35,340,43,12),(105,306,56,39),(135,248,53,37),(141,201,17,28),(155,177,-19,.3)),
    (.5, (44,340,11,14),(105,311,-14,40),(142,249,-30,43),(145,182,-49,32),(155,140,-79,.3)),
    (.44, (20,341,-29,14),(82,313,-76,40),(125,246,-99,44),(140,163,-116,.4)),
    (.49, (113,261,-35,9),(135,186,-54,29),(131,118,-79,22),(114,70,-100,.3)),
    (.38, (111,273,79,9),(137,230,80,18),(138,181,57,15),(128,145,38,.3)),
    (.41, (126,211,-39,6),(144,169,-41,13),(143,134,-67,10),(142,105,-95,.3)),
    (0, (107,205,-68,8),(124,140,-78,29),(108,98,-69,23),(98,52,-80,.3)),
]

_TAPER = [
    (0, (99,239,37,18),(117,182,26,40),(122,145,7,25),(119,134,-19,.3)),
    (0, (104,251,-8,16),(126,179,-21,42),(117,133,-44,29),(101,83,-55,.3)),
    (0, (97,254,-55,16),(115,173,-75,45),(109,119,-85,32),(81,76,-85,.3)),
    (.4, (90,244,75,11),(112,190,65,29),(113,148,48,16),(105,99,43,.3)),
    (0, (94,220,60,8),(115,171,63,13),(110,132,65,7),(104,117,62,.3)),
    (.41, (100,255,72,15),(136,210,46,39),(142,176,-8,32),(139,145,-72,.3)),
    (.44, (93,292,49,13),(131,239,12,42),(148,199,-47,36),(132,143,-122,.3)),
    (.5, (85,303,9,14),(127,269,-35,41),(138,226,-88,40),(136,191,-147,.3)),
    (.46, (109,221,-8,13),(135,176,-59,33),(120,139,-94,26),(100,87,-114,.3)),
    (.44, (122,226,60,6),(140,192,34,13),(149,166,-7,9),(154,156,-41,.3)),
    (.42, (129,242,22,5),(149,208,-16,14),(153,186,-54,10),(148,158,-95,.3)),
]


def _lock(surface, gleam, *guide):
    # A shallow convex face, a rolled seam and a deeper dark return. Vary the
    # stroke length across the section so the light ends in a tapered brush mark.
    section = ((1,0,.1,0),(.93,.47,.48,0),(.79,.71,.83,.05),(.53,.91,.98,.38),
               (.15,1,1,1),(-.12,.99,1,.92),(-.43,.92,.97,.24),(-.68,.78,.89,0),
               (-.77,.56,.46,0),(-.85,.53,.67,0),(-1,0,.09,0),(-.79,-.68,.08,0),
               (0,-1,.11,0),(.75,-.68,.15,0))
    if not gleam or max(p[3] for p in guide) < 16:
        section = ((1,0,.1,0),(.76,.71,.9,.15),(.15,1,1,1),(-.48,.87,.97,.22),
                   (-.81,.58,.56,0),(-1,0,.09,0),(-.6,-.8,.1,0),(.56,-.8,.14,0))
    keys = [(j,*p) for j,p in enumerate(guide)]
    steps = (6 if gleam else 4)*(len(keys)-1)
    rows, tones = [], []
    for i in range(steps+1):
        t = i/steps
        k = t*(len(keys)-1)
        u,h,x,width = _curve(keys,k)
        width = max(.32,width*(1-.96*_unit(1-k)**2)*(1-.38*_unit((t-.6)/.4)**2))
        center = Vector((u,h,x))
        tangent = (Vector(_curve(keys,k+.02)[:3])-Vector(_curve(keys,k-.02)[:3])).normalized()
        radial = Vector((1.32*u,h-201,x+10))
        across = tangent.cross(radial).normalized()
        normal = across.cross(tangent)
        center -= radial.normalized() * (40*_unit(1-k)**4)
        ring, colors = [], []
        for lateral, relief, light, brush in section:
            depth = width*(.205 if relief > 0 else .53)
            v = center + across*(lateral*width) + normal*(relief*depth)
            ring.append(_world(*v))
            if gleam:
                # The colour follows each strand even when the head turns. The
                # tips cool down again, separating the ends from the layer below.
                peak = t - gleam + .075*lateral
                mark = exp(-(peak/(.045+.068*brush))**2)
                value = _unit((v.y + .12*v.z + 8*lateral - 83)/191)
                warm = _mix('413847','64564f',value*value*(3-2*value))
                warm = _mix(warm,'423542',.55*t**5)
                warm = _mix(warm,'ac917a',brush*(.39*mark+.07)*_unit((h-90)/124))
            else:
                warm = _mix('372f3c','584843',(v.y-80)/169)
            fill = .33+.24*_unit(relief+.4)
            colors.append(_mix('272332',warm,fill+(1-fill)*light))
        rows.append(ring)
        tones.append(colors)
    _paint(surface,rows,tones,True)


def _back(surface, swept):
    # Turn the lower tier in towards the neck, inside the hood. The short cut
    # curves towards one side as a group instead of fanning out at the ends.
    def around(a, h, radius, w):
        taper = _unit((177-h)/115)
        if swept:
            a *= 1-.17*taper
            h += 17*taper
            radius -= 5*taper
        radius -= 7 + 13*taper
        return radius*.83*sin(a), h, -10-radius*cos(a), w

    for a, drift, tip, breadth in [(-1.04,-.11,72,39),(-.77,.08,54,39),(-.49,.24,66,36),
                                   (-.18,.13,47,42),(.14,.24,62,37),(.41,.07,49,34),
                                   (.72,.21,68,39),(1.04,.1,64,38)]:
        _lock(surface,0,around(a,252,139,15),around(a,169,163,breadth),
              around(a+drift*.26,97,145,breadth*.94),around(a+drift,tip,96+tip*.35,.35))
    for a, drift, tip in [(-.86,.21,63),(-.56,.29,51),(-.19,.09,57),(.14,.12,44),(.47,.22,65),(.86,.02,55)]:
        _lock(surface,0,around(a-.15,201,143,12),around(a,143,161,28),
              around(a+.46*drift,87,146,19),around(a+drift,tip,114,.35))
    for a, drift, tip, breadth, gleam in [(-1.07,-.17,159,32,.54),(-.83,.08,118,37,.49),
                                         (-.55,.28,95,37,.52),(-.28,.31,157,31,.56),
                                         (.04,.15,107,39,.48),(.36,.34,131,38,.52),
                                         (.73,.19,110,37,.46),(1.04,.23,170,34,.49)]:
        if swept:
            drift = -.48*a+.23
            tip += 23
        _lock(surface,gleam,around(a*.6-.18,343,37,12),around(a-.22,341,79,breadth*.7),
              around(a-.12,299,131,breadth*.87),around(a,236,168,breadth),
              around(a+drift*.46,tip+38,172,breadth*.61),around(a+drift,tip,170,.3))
    # A few longer blades ride above the main arc all the way to their tips.
    for a, drift, tip in [(-.82,.16,157),(-.44,.34,138),(.09,.33,167),(.52,.34,147),(.86,.24,174)]:
        if swept:
            drift = -.42*a+.29
        _lock(surface,.47,around(a-.39,335,85,5),around(a-.16,291,151,14),
              around(a+.11*drift,240,182,18),around(a+.53*drift,tip+30,186,11),
              around(a+drift,tip,185,.3))


def _hair(surface, swept):
    _cap(surface, swept)
    _back(surface, swept)
    for side in (-1, 1):
        for gleam, *guide in _TAPER if swept else _TEMPLES:
            _lock(surface,gleam,*[(side*u,h,x,w) for u,h,x,w in guide])
    for stroke in _SWEEP if swept else _FRINGE + _CROWN:
        _lock(surface,*stroke)


def build_portrait(bind, surface, loft, ball, line, tube, ridge):
    bind('Face', 'Head')
    _sculpt(expression(surface, 'mouth'))
    _features(surface)
    for side in (-1, 1):
        _ear(surface, side)
        _eye(surface, side)
    bind('Hair0', 'Head')
    _hair(surface, swept=False)
    bind('Hair1', 'Head')
    _hair(surface, swept=True)
