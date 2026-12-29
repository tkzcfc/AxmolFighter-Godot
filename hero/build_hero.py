"""Blender --background --factory-startup --python build_hero.py [-- ling|lilim]

All dimensions in metres, +X forward, +Y up, +Z right. Geometry is authored in
bind space. Seventeen mesh objects share one armature, including the grip socket.
"""
import hashlib
import math as m
import sys
from pathlib import Path
from runpy import run_path
from types import SimpleNamespace

import bpy
from mathutils import Quaternion, Vector as V

actor = 'swordsman'
if '--' in sys.argv:
    args = sys.argv[sys.argv.index('--') + 1:]
    if len(args) != 1 or args[0] not in ('ling', 'lilim'):
        raise ValueError('Expected -- ling or -- lilim, or omit -- for the default hero')
    actor = args[0]

bpy.ops.wm.read_factory_settings(use_empty=True)
build_portrait = run_path(str(Path(__file__).resolve().with_name('portrait.py')))['build_portrait']
ink, charcoal, seam, milk = '111114','373739','80828b','fffefe'
FABRIC, LEATHER, METAL, CRYSTAL, PORTRAIT = range(5)
skin, blush, shadow = 'fff5e5', 'f4cebf', 'bb7776'
O, X, Y, Z = map(V, [(0,0,0), (1,0,0), (0,1,0), (0,0,1)])


def axes(v):
    return v.x, -v.z, v.y


def armature():
    data = bpy.data.armatures.new('Swordsman')
    obj = bpy.data.objects.new('Armature', data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode='EDIT')

    def bone(name, head, tail, parent=None):
        b = data.edit_bones.new(name)
        b.head, b.tail = axes(V(head)), axes(V(tail))
        if parent:
            b.parent = data.edit_bones[parent]
            b.use_connect = (b.head - b.parent.tail).length < 1e-6

    bone('Root',O,(0,.15,0))
    bone('Hips',(0,1.085,0),(0,1.22,0),'Root')
    bone('Spine',(0,1.22,0),(0,1.435,0),'Hips')
    bone('Chest',(0,1.435,0),(0,1.778,0),'Spine')
    bone('Neck',(0,1.778,0),(0,1.858,0),'Chest')
    bone('Head',(0,1.858,0),(0,2.135,0),'Neck')
    for s,side in [(1,'Right'),(-1,'Left')]:
        z = .244*s
        bone(side+'Shoulder',(0,1.679,.058*s),(0,1.679,z),'Chest')
        bone(side+'UpperArm',(0,1.679,z),(0,1.34,z),side+'Shoulder')
        bone(side+'LowerArm',(0,1.34,z),(0,1.054,z),side+'UpperArm')
        bone(side+'Hand',(0,1.054,z),(0,.975,z),side+'LowerArm')
        z = .105*s
        bone(side+'UpperLeg',(0,1.085,z),(0,.602,z),'Hips')
        bone(side+'LowerLeg',(0,.602,z),(0,.118,z),side+'UpperLeg')
        bone(side+'Foot',(0,.118,z),(.139,.047,z),side+'LowerLeg')
        bone(side+'Toes',(.139,.047,z),(.223,.047,z),side+'Foot')
        bone(side+'Coat',(-.071,1.23,.098*s),(-.354,.49,.247*s),'Hips')
    bone('Grip',(0,.975,.244),(.16,.975,.244),'RightHand')
    bone('Scarf',(-.142,1.82,.112),(-.61,1.685,.112),'Chest')
    bpy.ops.object.mode_set(mode='OBJECT')
    return obj


def blend(a, b, value, lo, hi):
    t = max(0,min(1,(value-lo)/(hi-lo)))
    t = t*t*(3-2*t)
    if t < .001:
        return {a:1}
    if t > .999:
        return {b:1}
    return {a:1-t,b:t}


def torso(x,y,z):
    if y < 1.35:
        return blend('Hips','Spine',y,1.175,1.32)
    return blend('Spine','Chest',y,1.37,1.54)


class Mesh:
    def __init__(self):
        self.vertices, self.faces, self.colors = [], [], []
        self.weights = []
        self.finish_uv, self.caps = [], []
        self.expression_uv = {}

    def point(self, v, weights, color, kind, outline):
        self.vertices.append(axes(V(v)))
        self.weights.append(weights)
        self.colors.append(color)
        self.finish_uv.append((kind/4,1-outline))
        return len(self.vertices)-1

    def stitch(self, lower, upper, closed=True):
        n=len(lower)
        assert len(upper)==n
        for j in range(n if closed else n-1):
            k=(j+1)%n
            self.faces.append((lower[j],upper[j],upper[k],lower[k]))

    def finish(self, name, rig):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(self.vertices, [], self.faces)
        colors = mesh.color_attributes.new('Palette', 'FLOAT_COLOR', 'POINT')
        for c, code in zip(colors.data, self.colors):
            c.color_srgb = [v / 255 for v in bytes.fromhex(code)] + [1]
        # Store finish and silhouette width separately from the painted gradient.
        uv = mesh.uv_layers.new(name='Finish')
        for loop in mesh.loops:
            uv.data[loop.index].uv = self.finish_uv[loop.vertex_index]
        if self.expression_uv:
            assert name == 'Face'
            mask = mesh.uv_layers.new(name='Expression')
            for loop in mesh.loops:
                region, value = self.expression_uv.get(loop.vertex_index, (0, 0))
                mask.data[loop.index].uv = region, 1-value
        # Only harden the cut ends of clothing and weapons. The entire head,
        # including the hair shell and the ear ornament, keeps smooth normals.
        mesh.shade_smooth()
        for index in self.caps:
            mesh.polygons[index].use_smooth = False
        mesh.update()
        node = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(node)
        node.parent = rig
        groups = {b.name:node.vertex_groups.new(name=b.name) for b in rig.data.bones}
        for idx, weights in enumerate(self.weights):
            assert 1 <= len(weights) <= 4 and abs(sum(weights.values()) - 1) < 1e-6
            for bone, weight in weights.items():
                groups[bone].add([idx], weight, 'REPLACE')
        node.modifiers.new('Skin', 'ARMATURE').object = rig


meshes = {name:Mesh() for name in (
    'Body','Face','Gloves','Hair0','Hair1','Suit0','Suit1','Pants0','Pants1',
    'Boots0','Boots1','Collar0','Collar1','Blade0','Blade1','BaseTop','BaseLegs')}
sole_contacts = []


def bind(name, weights, finish=FABRIC):
    global current, influences, material
    current = meshes[name]
    material = PORTRAIT if weights == 'Head' else finish
    influences = weights if callable(weights) else lambda x,y,z: {weights:1}


def surface(rows, color, closed=False, *, finish=None, outline=None, caps=True, expression_uv=None):
    n = len(rows[0])
    start = len(current.vertices)
    kind = material if finish is None else finish
    if outline is None:
        outline = float(closed and kind != PORTRAIT and n >= 10)
    for r, row in enumerate(rows):
        ring=[]
        for j,v in enumerate(row):
            if callable(color):
                tint_at_vertex=color(r/(len(rows)-1),j/(n-1))
            else:
                tint_at_vertex=color if isinstance(color, str) else color[r]
            ring.append(current.point(v,influences(*v),tint_at_vertex,kind,outline))
            if expression_uv is not None:
                current.expression_uv[ring[-1]] = expression_uv[r][j]
        if r:
            current.stitch(previous,ring,closed)
        previous=ring
    if closed and caps:
        if kind != PORTRAIT:
            current.caps.extend((len(current.faces), len(current.faces)+1))
        current.faces.extend([tuple(range(start, start+n)), tuple(reversed(ring))])


def loft(color, profile, z=0, n=16, *, outline=None):
    angles = [m.tau * i/n for i in range(n)]
    surface([[(x + rx*m.cos(t), y, z + rz*m.sin(t)) for t in angles]
             for y, x, rx, rz in profile], color, True, outline=outline)


def section_at(profile, y):
    for lower, upper in zip(profile, profile[1:]):
        if y <= upper[0]:
            t = max(0, (y-lower[0])/(upper[0]-lower[0]))
            return tuple(a+t*(b-a) for a,b in zip(lower[1:],upper[1:]))
    return profile[-1][1:]


def on_loft(profile, y, z, angle, relief=0):
    x, width, depth = section_at(profile,y)
    return x+(width+relief)*m.cos(angle), y, z+(depth+relief)*m.sin(angle)


def tube(color, start, end, radius, n=9):
    a, b = V(start), V(end)
    u = (b-a).orthogonal().normalized() * radius
    v = u.cross((b-a).normalized())
    ring = [u*m.cos(m.tau*i/n)+v*m.sin(m.tau*i/n) for i in range(n)]
    surface([[p+r for r in ring] for p in (a,b)], color, True)


def line(color, points, r):
    for a, b in zip(points, points[1:]):
        tube(color, a, b, r, 6)


def ball(color, x, y, z, w, h, d, n=12):
    loft(color, [(y+h*m.sin(t), x, w*m.cos(t), d*m.cos(t))
                 for t in (-1.45,-.94,-.48,0,.48,.94,1.45)], z, n)


def ridge(color, path, axis, depth):
    # Tapered, folded strips for hair, creases, scarf folds and blade facets.
    u, v = V(axis).normalized(), V(depth)
    rows = []
    for x,y,z,r in path:
        p = V((x,y,z))
        rows.append([p-u*r,p+v*r,p+u*r,p-v*r*.35])
    surface(rows,color,True)


def curve(color, points, radii, finish=FABRIC, n=8):
    """Smooth taper without the bead-like joints of separate line segments."""
    points = [V(p) for p in points]
    rows = []
    for k, (p,r) in enumerate(zip(points, radii)):
        tangent = (points[min(k+1,len(points)-1)]-points[max(k-1,0)]).normalized()
        if k == 0:
            u = tangent.orthogonal().normalized()
        else:
            u = (u-tangent*u.dot(tangent)).normalized()
        v = u.cross(tangent)
        rows.append([p+r*(u*m.cos(t)+v*m.sin(t)) for t in (m.tau*j/n for j in range(n))])
    surface(rows,color,True,finish=finish,outline=0)


def cut(fn, color, *, rows=20, cols=16, depth=(.009,0,0), lining=ink, reverse=False, outline=.7):
    """Thin doubled fabric. u runs across the grain, t from shoulder to hem."""
    grid = [[V(fn(i/rows,j/cols)) for j in range(cols+1)] for i in range(rows+1)]
    if callable(depth):
        back = [[V(depth(i/rows,j/cols)) for j in range(cols+1)] for i in range(rows+1)]
    else:
        back = [[v+V(depth) for v in row] for row in grid]
    if reverse:
        grid = [row[::-1] for row in grid]
        back = [row[::-1] for row in back]
    surface(grid,(lambda t,u:color(t,1-u)) if reverse and callable(color) else color,outline=outline)
    surface([row[::-1] for row in back],lining,outline=outline)
    # Stitch side walls to the two skins, preserving hard folded hems.
    for k in (0,-1):
        seam = [[a[k],b[k]] for a,b in zip(grid,back)]
        surface(seam if k else [row[::-1] for row in seam],lining,outline=0)
    surface([back[0],grid[0]],lining,outline=0)
    surface([grid[-1],back[-1]],lining,outline=0)


def tint(a,b,t):
    # Broad painted bounce and contact shadows, independent of the camera.
    t=min(1,max(0,t))
    return bytes(round(x+(y-x)*t) for x,y in zip(bytes.fromhex(a),bytes.fromhex(b))).hex()


def patch(fn,color,rows=6,cols=10,finish=FABRIC):
    # Painted panels follow the underlying garment's curvature and skin weights.
    surface([[fn(t/rows,u/cols) for u in range(cols+1)] for t in range(rows+1)],
            color,finish=finish,outline=0)


def legs(i,s,side):
    # All three cuts tuck inside either boot. Keep a common split and ring
    # count at the seat, but shape the cloth independently of the leg bones.
    z=.105*s
    hip,knee,foot=side+'UpperLeg',side+'LowerLeg',side+'Foot'
    def weight(x,y,z):
        if y>.91:
            return blend(hip,'Hips',y,.986,1.151)
        if y>.25:
            return blend(knee,hip,y,.524,.684)
        return blend(foot,knee,y,.085,.185)
    bind('BaseLegs' if i is None else f'Pants{i}',weight)
    # Height, centre, depth, width, bias of the fold, dye at its crest.
    profile=[(.128,-.005,.039,.036,0,ink),(.205,-.009,.038,.036,0,'17171a'),
             (.278,-.012,.041,.039,.002,'1e1e21'),(.339,-.018,.049,.044,.004,'232326'),
             (.427,-.021,.061,.051,.007,'27272a'),(.472,-.019,.062,.052,.006,'262629'),
             (.543,-.011,.054,.047,.009,'1c1b20'),(.587,-.002,.054,.049,.006,'15151a'),
             (.61,.006,.061,.055,.003,'1b1b20'),(.633,.009,.062,.054,.009,'323236'),
             (.655,.006,.059,.052,.011,'2d2d31'),(.682,.003,.064,.057,.013,'38383b'),
             (.735,0,.069,.061,.011,'363639'),(.81,-.004,.081,.069,.014,'3c3b3d'),
             (.897,-.007,.096,.078,.012,'383739'),(.954,-.008,.104,.086,.01,'2b2a2d')]
    if i==1:
        profile[6:]=[(.501,-.019,.067,.055,.023,'383449'),(.516,-.016,.062,.053,.021,'22202e'),
            (.54,-.013,.069,.058,.015,'494359'),(.589,-.003,.064,.055,.009,'302e43'),
            (.627,.006,.069,.06,.008,'343047'),(.672,.005,.069,.063,.01,'3f3951'),
            (.69,.001,.082,.071,.021,'272337'),(.712,-.002,.089,.075,.024,'514961'),
            (.736,.001,.082,.071,.019,'332d42'),(.776,-.003,.091,.078,.009,'4c455e'),
            (.841,-.005,.098,.083,.01,'474159'),(.915,-.007,.106,.09,.01,'413b50'),
            (.954,-.008,.108,.091,.01,'302c3b')]
    shape=[row[:-1] for row in profile]
    def leg(y,a,h=0):
        x,d,w,step=section_at(shape,y)
        compression=m.exp(-((y-.639)/.084)**2)
        if i is None:
            d*=.96
            w*=.94
            step*=.48
        else:
            # Slant the ridge at the knee across the leg; the dark hollow
            # follows the raised edge when the shin folds under the thigh.
            h+=.0017*m.sin(4*a+17*y)+.0027*m.sin(5*a-26*y*s)*compression
            y+=.009*compression*m.sin(2*a*s+28*y)
        return (x+(d+h)*m.cos(a),y+step*m.cos(a),z+(w+h)*m.sin(a))
    for k,(y,_,_,_,_,color) in enumerate(profile):
        ring=[]
        for j in range(32):
            a=j*m.tau/32
            dye=tint(color,'0f1018',.37*max(0,-s*m.sin(a)))
            if i==1 and y<.5:
                dye=tint(dye,'393852',.5)
            if i is None:
                dye=tint(dye,'202331',.6)
            p=leg(y,a)
            ring.append(current.point(p,weight(*p),dye,FABRIC,.83))
        if k:
            current.stitch(previous,ring)
        else:
            current.caps.append(len(current.faces))
            current.faces.append(tuple(ring))
        previous=ring

    # A curved outseam ties the calf to the thigh. The training tights use
    # a wider flatlock insert, with no raised folds or leather hardware.
    def seam(t,u):
        y=.205+.73*t
        a=1.47+.16*m.cos(t*m.tau)+(u-.5)*(.25 if i is None else .092)
        return leg(y,s*a,.0026)
    patch(seam,('16171c','262336','414554')[2 if i is None else i],36,2)
    if i is None:
        for h in (.409,.427):
            patch(lambda t,u:leg(h+.009*t+.049*u,s*(1.25+.81*u),.0034),'707890',2,8)
        return ring

    for front in (0,m.pi):
        for k in (0,1):
            def crease(t,u):
                a=front+s*(1.34-(1.13-.28*k)*t)
                return leg(.591+.073*k+(.031-.054*k)*t+.013*(1-.91*t)*u,a,.003)
            patch(crease,'18181f' if not i else '252033',10,2)
    if not i:
        # Long side yoke, two rows of topstitching and a diagonal hand pocket.
        def yoke(t,u):
            return leg(.654+.294*t,s*(1.25+.58*u+.23*t),.002)
        patch(yoke,'24242a',14,6)
        for u in (0,.095):
            curve('46474f',[yoke(j/14,u) for j in range(15)],[.001]*15,n=5)
        patch(lambda t,u:leg(.927+.012*t-.074*u,s*(.43+.93*u),.0035),'17171a',2,12)
        return ring

    # Articulated knee shield with two floating edges and indigo hinges.
    def guard(t,u,h=0):
        a=(2*u-1)*(.79+.28*m.sin(t*m.pi))
        y=.542+.137*t+.035*abs(a)*(1-1.5*t)
        return leg(y,a,.005+h+.01*(1-abs(a))*m.sin(m.pi*t))
    cut(guard,lambda t,u:tint('242333','46475f',1-abs(2*u-1)),rows=9,cols=12,
        depth=lambda t,u:guard(t,u,-.008),outline=.3)
    for k in (0,1):
        patch(lambda t,u:guard(.23+.19*k+.12*abs(2*u-1)+.037*t,u,.0018),'191929',2,12)
    patch(lambda t,u:guard(.91+.04*t,.12+.76*u,.0016),'716d8c',1,12)
    # Offset shin inlay tapering down from the leg armour.
    for sign in (-1,1):
        def shin(t,u):
            return leg(.263+.24*t,sign*(.86+.51*t+(.12+.25*t)*u),.0024)
        patch(shin,'242435',9,4)
        curve('646080',[shin(j/10,0) for j in range(11)],[.0014]*11,n=5)
    for height,tilt in ((.752,.024),(.881,-.032)):
        def web(t,u):
            a=u*m.tau
            return leg(height+.028*t+tilt*m.cos(a+.5*s),a,.005)
        patch(web,'1b1b29',3,40,LEATHER)
        patch(lambda t,u:web(.12+.07*t,u),'524d65',1,40)
    # Bellows pocket with separate flap, bartack and brushed snap on the
    # outside only. A short keeper on the opposite leg breaks the symmetry.
    if s>0:
        def pouch(t,u,h=0):
            a=.61+1.2*u
            y=.756+.153*t+.014*u
            return leg(y,a,.018+.007*(1-abs(2*u-1))+h)
        cut(pouch,'373549',rows=8,cols=12,depth=lambda t,u:pouch(t,u,-.023),lining='1c1b2a',outline=.44)
        def flap(t,u,h=0):
            return pouch(.69+.31*t+.083*abs(2*u-1),u,h+.007)
        cut(flap,'59516d',rows=3,cols=12,depth=lambda t,u:flap(t,u,-.009),lining='202030',outline=.32)
        curve('9594b4',[flap(.15,k/12,.001) for k in range(13)],[.001]*13,n=5)
        patch(lambda t,u:pouch(.42+.41*t,.44+.12*u,.011),'1b1c2a',5,2,LEATHER)
        tube('bfc5d9',pouch(.56,.5,.01),pouch(.56,.5,.015),.007,10)
    else:
        patch(lambda t,u:leg(.72+.171*t,s*(.72+.34*u+.46*t),.008),'272336',12,4,LEATHER)
        for dy in (0,.026):
            patch(lambda t,u:leg(.789+dy+.007*t,s*(.825+.51*u),.011),'a6a4c9',1,6,METAL)
    return ring


def boots(i,s,side):
    z=.105*s
    foot,knee=side+'Foot',side+'LowerLeg'
    def shoe_weight(x,y,z):
        if x>.125:
            return blend(foot,side+'Toes',x,.125,.19)
        return blend(foot,knee,y-max(0,x)*.66,.085,.185)
    bind(f'Boots{i}',shoe_weight,LEATHER)
    # Ground, toe roll and welt are the original three rigid rings. The
    # upper starts above the welt, so changing the last can't move a contact.
    sole=[(0,.063,.16,.066),(.021,.063,.167,.077),(.043,.063,.167,.076)]
    start=len(current.vertices)
    a16=[j*m.tau/16 for j in range(16)]
    rings=[[on_loft(sole,y,z,a) for a in a16] for y,*_ in sole]
    bevel=[on_loft(sole,.003,z,a) for a in a16]
    surface([rings[0],bevel],'393843',True,caps=False,outline=.34)
    surface(rings[1:],['191921','2e2e34' if not i else '393751'],True,caps=False,outline=.37)
    if i==0:
        sole_contacts.extend(range(start,start+16))
        sole_contacts.extend(range(start+32,start+64))

    # Inlay the enamel band into the bevel, never outside the toe roll.
    # The white rubber remains narrowest at the arch.
    band=[on_loft(sole,.015+.003*m.cos(2*a)+.001*m.cos(a),z,a) for a in a16]
    surface([bevel,band],milk if not i else 'bcc5f4',True,caps=False,outline=0)
    surface([band,rings[1]],'252531',True,caps=False,outline=0)
    # Underside in relief, not an overlay: each rib spans a pair of opposite
    # contacts. Keep grooves above the roll even when the toe bone flexes.
    ribs=[]
    for k in range(9):
        p=V(rings[0][k])
        q=V(rings[0][-k])
        if k==0 or k==8:
            ribs.append([p])
            continue
        rib=[p]
        # Sweep the blocks toward the toe, tapering the V at either end.
        for u in (.12,.17,.46,.5,.54,.83,.88):
            sweep=.019*m.sin(k*m.pi/8)*max(0,1-abs(2*u-1)/.66)
            relief=.006 if u in (.17,.5,.83) else .002
            rib.append(p.lerp(q,u)+Y*relief+X*sweep)
        ribs.append(rib+[q])
    for k,(a,b) in enumerate(zip(ribs,ribs[1:])):
        c='30303a' if not i else '3b3955'
        if len(a)==1 or len(b)==1:
            tip,row=(a[0],b) if k==0 else (b[0],a[::-1])
            indices=[current.point(p,shoe_weight(*p),c,FABRIC,0) for p in [tip]+row]
            for j in range(1,len(indices)-1):
                current.faces.append((indices[0],indices[j],indices[j+1]))
        else:
            # Retain the unbroken outer edge; recess two narrow channels
            # across the middle of each pad instead of adding raised strips.
            cuts=(0,.15,.22,.29,.5,.65,.72,.79,1)
            def tread(t):
                return [a[j].lerp(b[j],t)+Y*(.003 if t in (.22,.72) and 1<j<7 else 0)
                        for j in range(1,8)]
            rows=[tread(t) for t in cuts]
            for j in (0,-1):
                edge=[row[j] for row in rows]
                rim=[a[j],b[j]]+edge[::-1] if j==0 else [b[j],a[j]]+edge
                indices=[current.point(p,shoe_weight(*p),c,FABRIC,0) for p in rim]
                for n in range(1,len(indices)-1):
                    current.faces.append((indices[0],indices[n],indices[n+1]))
            block=('4d4c59','695f8a')[i]
            if k==4:
                block=('797987','978dc9')[i]
            def rubber(t,u):
                return '181824' if u==.5 or t in (.25,.75) else c if u in (0,1) else block
            surface(rows,rubber,finish=FABRIC)

    # A low toe box rising into a slim last and a heel counter. The short
    # runner and tall split-cuff boot have different collars and quarter cuts.
    last=[sole[-1],(.055,.057,.159,.071),(.069,.042,.141,.066),(.082,.029,.122,.063),
          (.102,.013,.104,.061),(.127,.002,.089,.059),(.151,-.006,.076,.056),
          (.179,-.009,.064,.054)]
    if i:
        last.extend([(.195,-.009,.061,.055),(.215,-.008,.058,.056)])
    else:
        last.extend([(.201,-.009,.059,.053),(.228,-.01,.056,.053),(.265,-.011,.058,.055)])
    height=last[-1][0]
    def upper(y,a,h=0):
        x,d,w=section_at(last,y)
        # Match the sixteen-sided sole up to the first leather row.
        arc=m.tau/16
        shrink=(1-m.cos(arc/2)/m.cos(a%arc-arc/2))*max(0,(.055-y)/.012)
        top=max(0,(y-.17)/(height-.17))
        return x+(d*(1-shrink)+h)*m.cos(a),y+top*(.009*m.cos(2*a)-.013*m.cos(a)),z+(w*(1-shrink)+h)*m.sin(a)
    rows=[[upper(y,j*m.tau/32) for j in range(32)] for y,*_ in last]
    rows.extend([[upper(height-.002,j*m.tau/32,-.009) for j in range(32)],
                 [upper(height-.034,j*m.tau/32,-.014) for j in range(32)]])
    dye=['1d1c21','303034','3e3d42','343439','2e2e33','202127','25252b','19191f']
    dye+=['252531','363344'] if i else ['25252a','242429','323236']
    surface(rows,[tint(c,'4c476c',.42*i) for c in dye]+[ink,ink],True,caps=False,outline=.45)
    curve(ink,[upper(height,j*m.tau/32) for j in range(33)],[.003]*33,LEATHER,6)

    # Stitched toe cap and rear heel cup. Raise the heel's swept side wings
    # above the quarter; use a second, narrower seam inside the leather edge.
    for heel in (False,True):
        def cap(t,u,h=0):
            r=2*u-1
            a=(m.pi if heel else 0)+r*(1.19 if heel else .94)
            top=.147-.068*abs(r) if heel else .077-.03*r*r
            return upper(.044+t*(top-.044),a,.0008+.0015*t+h)
        patch(cap,('202027','2c2943')[i] if heel else ('38373c','514b6e')[i],7,20,LEATHER)
        curve(ink,[cap(1,j/20,.0006) for j in range(21)],[.0021]*21,LEATHER,6)
        for j in range(14):
            patch(lambda t,u:cap(.83+.032*t,(j+.64*u)/14,.001),'777582' if not i else 'ada9cf',1,1)
    for sign in (-1,1):
        # Side panel and inset reflector arc. The runner has a forward swept
        # blade in pale violet, the leather boot a quiet graphite inset.
        def quarter(t,u,h=0):
            a=sign*(.86+1.31*u+.21*t)
            y=.054+.014*u+t*(.051+.029*u)
            return upper(y,a,h+.003)
        patch(quarter,'28272e' if not i else '312f4b',7,16,LEATHER)
        for k in range(2 if i else 1):
            def slash(t,u):
                return quarter(.08+.24*k+(.19 if i else .095)*t*(1-.9*u)+.55*u,.04+.89*u,.002)
            patch(slash,('505058','c7c8f9' if not k else '8f7ce0')[i],2,16,LEATHER)
    # Padded tongue and paired leather rails follow the flexing instep.
    def tongue(t,u,h=0):
        return upper(.078+(height-.07)*t,(u-.5)*(1.02-.3*t),h+.004)
    cut(tongue,'1b1b20' if not i else '292641',rows=16,cols=6,
        depth=lambda t,u:tongue(t,u,-.008),outline=.23)
    for sign in (-1,1):
        def rail(t,u):
            return upper(.078+.105*t,sign*(.38+.26*u+.11*t),.005)
        patch(rail,'303038' if not i else '514774',10,4,LEATHER)
        curve('6a6977' if not i else 'a09bc7',[rail(k/12,.95) for k in range(13)],[.0012]*13,n=5)
    if i==0:
        # Crossed laces, four pairs of gunmetal eyelets and a cuff keeper.
        for k in range(4):
            y=.089+.024*k
            for sign in (-1,1):
                a=sign*(.47+.029*k)
                tube('797d88',upper(y,a,.004),upper(y,a,.009),.006,8)
                if k<3:
                    pts=[upper(y+.024*t,a*(1-2*t),.01+.002*sign*m.sin(t*m.pi)) for t in (j/8 for j in range(9))]
                    curve('50515c',pts,[.0029]*9,FABRIC,6)
        for sign in (-1,1):
            def facing(t,u):
                return upper(.175+.081*t,sign*(.46+.34*t+.41*u),.003)
            patch(facing,lambda t,u:tint('323239','51515a',1-abs(2*u-1)),6,6,LEATHER)
        def strap(t,u,h=0):
            a=u*m.tau
            return upper(.18+.029*t-.011*m.cos(a-.26*s),a,.008+h)
        cut(strap,'232329',rows=3,cols=36,depth=lambda t,u:strap(t,u,-.012),outline=.25)
        patch(lambda t,u:strap(.15+.054*t,u,.001),'575862',1,36)
        for t in (0,1):
            pts=[strap(t,s*(.093+.11*j/8),.003) for j in range(9)]
            curve('9596a3',pts,[.0027]*9,METAL,6)
        for u in (.093,.203):
            curve('9596a3',[strap(k/4,s*u,.003) for k in range(5)],[.0027]*5,METAL,6)
        tube('b8bccb',strap(.5,s*.093,.006),strap(.5,s*.152,.006),.0021,6)
    else:
        # Twin overlapping closure straps instead of the high boot's laces.
        for k in (0,1):
            def cross(t,u,h=0):
                a=s*(1-2*k)*(1.24-2.37*u)
                return upper(.087+.021*k+.023*t+.054*u,a,.01+.005*k+h)
            cut(cross,('5c5687','8173b0')[k],rows=5,cols=24,
                depth=lambda t,u:cross(t,u,-.006),outline=0)
            for v in (.05,.93):
                patch(lambda t,u:cross(v+.04*t,u,.001),'a49cd4',1,24)
            patch(lambda t,u:cross(t,.814+.056*u,.002),'c5c9ef',4,3,METAL)
    # Heel stay extends to a folded pull tab, visible from the back.
    def stay(t,u,h=0):
        return upper(.055+t*(height-.04),m.pi+.39*(u-.5),.006+h+.009*max(0,t-.7))
    cut(stay,('33343c','5a5480')[i],rows=15,cols=4,depth=lambda t,u:stay(t,u,-.009),outline=.3)
    for y in (.38,.46):
        patch(lambda t,u:stay(y+.031*t,u,.002),'858699' if not i else 'bdbef2',1,4)


def trouser_seat(i,legs):
    # Both thighs share the inside saddle seam in a full split. The waistband
    # transitions completely to Hips before it disappears under the shirt.
    def weight(x,y,z):
        amount=blend('leg','Hips',y,.963,1.122).get('leg',0)
        right=min(1,max(0,.5+z/.136))
        weights={'RightUpperLeg':amount*right,'LeftUpperLeg':amount*(1-right),'Hips':1-amount}
        return {b:w for b,w in weights.items() if w}
    bind('BaseLegs' if i is None else f'Pants{i}',weight)
    def vertex(p,color):
        return current.point(p,weight(*p),color,FABRIC,.78)
    saddle=[]
    for k in range(9):
        t=k/4-1
        saddle.append(vertex((-.012+.104*t,.993+.043*t*t+.007*t,0),ink))
    halves={}
    for s in (1,-1):
        half=[saddle[-1]]
        for k in range(1,24):
            a=m.pi*k/24
            x=-.012+.104*m.cos(a)+.044*m.sin(2*a)
            y=1.036+.007*m.cos(a)-.03*m.sin(a)
            half.append(vertex((x,y,s*.199*m.sin(a)),'252336' if i else '1a1a20'))
        half.append(saddle[0])
        halves[s]=half
        top=half+saddle[1:-1]
        bottom=[legs[s][s*(k-4)%32] for k in range(32)]
        current.stitch(bottom[::s],top[::s])
    lower=halves[1][:-1]+halves[-1][:0:-1]
    waist=[(1.06,-.009,.136,.198),(1.087,-.009,.131,.194),(1.116,-.011,.125,.184),
           (1.122,-.011,.127,.185),(1.151,-.012,.121,.176),(1.16,-.012,.119,.172)]
    for row,c in zip(waist,['29292e','303039','1a1a24','33333c','292934','171722'],strict=True):
        y=row[0]
        dye=tint(c,'48415b',.47) if i else tint(c,'191b28',.52 if i is None else 0)
        upper=[vertex(on_loft(waist,y,0,k*m.tau/48),dye) for k in range(48)]
        current.stitch(lower,upper)
        lower=upper
    current.caps.append(len(current.faces))
    current.faces.append(tuple(reversed(lower)))
    for y in (1.128,1.147):
        patch(lambda t,u:on_loft(waist,y+.002*t,0,m.tau*u,.0015),'55586b',1,48)
    if i is None:
        return
    for a in (-2.56,-1.24,-.51,.51,1.24,2.56):
        patch(lambda t,u:on_loft(waist,1.106+.049*t,0,a+.099*u,.003),'1c1c26',5,3,LEATHER)
    for s in (-1,1):
        patch(lambda t,u:on_loft(waist,1.06+.059*t,0,s*(.048+.014*u),.002),'191922',4,1)
    patch(lambda t,u:on_loft(waist,1.12+.031*t,0,.38*(u-.5),.003),'686977' if not i else '8c86aa',3,8,METAL)
    patch(lambda t,u:on_loft(waist,1.126+.019*t,0,.284*(u-.5),.004),'252533',2,8,LEATHER)


def base_legs():
    trouser_seat(None,{s:legs(None,s,side) for s,side in ((1,'Right'),(-1,'Left'))})




def forearm(s,side):
    z=.244*s
    upper,lower,hand=side+'UpperArm',side+'LowerArm',side+'Hand'
    def weights(x,y,z):
        return blend(lower,upper,y,1.27,1.416)
    bind('Body',weights,PORTRAIT)
    profile=[(1.079,0,.018,.018),(1.085,0,.033,.03),(1.136,.003,.038,.033),
             (1.212,.003,.048,.043),(1.275,-.002,.052,.046),(1.336,-.009,.05,.045),
             (1.409,0,.047,.044)]
    def arm_color(t,u):
        bounce = m.cos(m.tau*u*16/15-.66*s)
        return tint(blush,skin,.53+.73*bounce-max(0,t-.56)*2.8)
    loft(arm_color,profile,z)
    # A round wrist under the cuff lets the sword hand swivel without pinching
    # bare skin. Only the soft gusset follows the hand; the strap stays put.
    bind('Gloves',lambda x,y,z:blend(lower,hand,y,1.062,1.003),LEATHER)
    loft([ink,'232329','303036','19191e',ink],[(1.021,0,.035,.034),
         (1.033,0,.046,.043),(1.05,0,.046,.043),(1.066,0,.042,.04),(1.078,0,.04,.039)],z,24,outline=.28)
    bind('Gloves',lower,LEATHER)
    cuff=[(1.049,0,.038,.036),(1.062,0,.044,.042),(1.067,0,.047,.045),
          (1.082,0,.046,.044),(1.086,0,.045,.043),(1.0875,0,.029,.027)]
    loft([ink,ink,'303036','202025',ink,ink],cuff,z,24,outline=.35)
    strap=[on_loft(cuff,1.071+.01*k/16,z,s*(1.33+.86*k/16),.0008) for k in range(17)]
    curve('56555a',strap,[.00085]*17,LEATHER,5)

    bind('Gloves',hand,LEATHER)
    # Inward face follows the wrap of the grip. The empty palm is flatter.
    # Sections: height, centre across hand, half-span, inner and outer depth.
    if s>0:
        palm=[(.951,-.003,.042,.023,.041),(.967,-.001,.05,.021,.048),
              (.983,0,.052,.021,.05),(.997,.001,.052,.011,.049),
              (1.007,.002,.05,-.008,.047),(1.022,.002,.046,-.026,.043),
              (1.035,0,.035,-.03,.035),(1.05,0,.022,-.022,.022)]
    else:
        palm=[(.946,-.002,.041,.001,.027),(.957,0,.049,-.009,.035),
              (.978,0,.051,-.017,.041),(.998,.001,.051,-.021,.042),
              (1.018,.002,.047,-.026,.04),(1.043,0,.038,-.031,.035),
              (1.062,0,.032,-.028,.028)]
    def leather(y,a,h=0):
        x,w,inside,outside=section_at(palm,y)
        def flat(q):
            return m.copysign(abs(q)**.72,q)
        return V((x+(w+h)*flat(m.cos(a)),y,z+s*((outside+inside)/2+((outside-inside)/2+h)*flat(m.sin(a)))))
    surface([[leather(y,s*m.tau*k/32) for k in range(32)] for y,*_ in palm],
            lambda t,u:tint('151519','35353a',m.sin(t*m.pi)*(.76+.24*m.sin(u*m.tau*s))),True,outline=.32)
    # The reinforced opening sits on the back, not at the fingertips. Clipped
    # corners, piping and saddle stitches follow the curvature of the leather.
    def vent(t,u,h=.00075):
        span=.435-.092*max(0,1-5*min(max(0,t),max(0,1-t)))
        return leather(.986+.021*t+.004*(u-.5),m.pi/2+span*(u*2-1),h)
    patch(vent,lambda t,u:tint('d79a87',skin,min(1,3.2-3*t)*(.92-.31*u**4)),10,18,PORTRAIT)
    edge=[vent(k/10,0,.0016) for k in range(10)]+[vent(1,k/16,.0016) for k in range(16)]
    edge+=[vent(1-k/10,1,.0016) for k in range(10)]+[vent(0,1-k/16,.0016) for k in range(17)]
    curve(ink,edge,[.0021]*len(edge),LEATHER,6)
    for t in (-.22,1.22):
        for k in range(9):
            curve('858080',[vent(t,(k+u)/9,.001) for u in (.13,.69)],[.00056]*2,LEATHER,5)
    for flank in (1,-1):
        seam_pts=[leather(.964+.068*u,m.pi/2+flank*(.8+.3*abs(1-u*2)),.0006) for u in (k/16 for k in range(17))]
        curve('48484d',seam_pts,[.00115]*17,LEATHER,5)

    # Continuous leather between phalanges, with narrower articulated creases.
    # The four fingers curl around a common 21 mm radius, not through the hilt.
    def digit(path,scale):
        pts=[V((x,y,z+s*d)) for x,y,d,_,_ in path]
        rows=[]
        for k,(p,(_,_,_,r,_)) in enumerate(zip(pts,path)):
            tangent=(pts[min(k+1,len(pts)-1)]-pts[max(0,k-1)]).normalized()
            if not k:
                across=X.copy()
            across=(across-tangent*tangent.dot(across)).normalized()
            normal=across.cross(tangent)
            rows.append([p+r*scale*(across*m.cos(a)+normal*(1.07*m.sin(a))) for a in (m.tau*j/12 for j in range(12))])
        surface(rows,[row[-1] for row in path],True,outline=.26)
    for j in range(4):
        x=(.036,.011,-.014,-.0365)[j]
        scale=(1,1,.956,.846)[j]
        if s>0:
            path=[]
            for degree,r,c in [(-4,.012,ink),(13,.014,'303036'),(32,.0138,'39393e'),
                               (46,.012,'222228'),(51,.0118,'18181c'),(58,.0132,'353539'),
                               (84,.0131,'303035'),(110,.012,'242429'),(118,.011,'15151a'),
                               (130,.012,'323238'),(157,.0118,'2c2c31'),(180,.011,'27272b'),
                               (198,.009,'202025'),(207,.005,ink),(210,.0018,ink)]:
                a=m.radians(degree-(0,-3,2,9)[j]*max(0,degree/210))
                radius=.021+1.07*r*scale
                path.append((x,.975-radius*m.sin(a),radius*m.cos(a),r,c))
        else:
            length=(.072,.079,.074,.059)[j]
            path=[(x*(1+.085*t),.96-length*t,d-j*.003*t,r,c) for t,d,r,c in [
                (-.23,.022,.012,ink),(0,.022,.014,'38383d'),(.17,.02,.013,'303035'),
                (.41,.015,.0126,'27272c'),(.46,.013,.0117,'1a1a20'),(.52,.011,.0128,'343439'),
                (.71,.002,.012,'29292e'),(.77,-.002,.0106,'18181c'),(.84,-.007,.0113,'303035'),
                (.95,-.017,.0107,'29292e'),(.995,-.024,.008,'202025'),(1,-.029,.003,ink)]]
        digit(path,scale)
    thumb=[(.023,1.029,-.002,.016,ink),(.038,1.017,-.01,.02,'303035'),(.048,1.007,-.024,.018,'39393c')]
    if s>0:
        thumb+=[(.051,.995,-.034,.015,'222228'),(.048,.986,-.045,.016,'323238'),
                (.038,.975,-.053,.015,'303034'),(.024,.966,-.054,.013,'26262c'),(.016,.964,-.05,.006,ink)]
    else:
        thumb+=[(.054,.988,-.03,.016,'313137'),(.052,.973,-.033,.014,'202025'),
                (.046,.963,-.034,.015,'343439'),(.035,.949,-.036,.013,'2b2b30'),(.029,.944,-.036,.006,ink)]
    digit(thumb,1)


def sleeve_pattern(i,s):
    z=.244*s
    # Offset the underarm gathers around the elbow. Opposing folds taper
    # into the inside seam; the upper arm stays smooth across the chest tape.
    lift=.034*i
    puff=[(1.288+lift,0,.056,.052,0,'18181d'),(1.318+lift,-.003,.073,.066,.006,'38373b'),
          (1.343+lift,-.007,.083,.073,.017,'474549'),(1.355+lift,-.008,.076,.065,.019,'242327'),
          (1.365+lift,-.006,.072,.066,.016,'17171c'),(1.39+lift,-.009,.092,.086,.003,'39383a'),
          (1.411+lift,-.009,.098,.092,-.011,'4c4a4b'),(1.431+lift,-.01,.089,.082,-.019,'39383d'),
          (1.445+lift,-.006,.08,.073,-.019,'202126'),(1.479+lift,.002,.09,.082,-.002,'454448'),
          (1.523+lift*.6,.002,.077,.069,.005,'424144'),(1.577,0,.074,.064,0,'403f42'),
          (1.623,-.002,.075,.063,0,'444346'),(1.651,-.005,.073,.059,0,'474648'),
          (1.676,-.005,.065,.051,0,'49494c'),(1.697,-.005,.049,.04,0,'49484b'),
          (1.711,-.005,.028,.024,0,'424146'),(1.717,-.006,.009,.009,0,'36353a')]
    profile=[row[:-1] for row in puff]
    def point(y,a,h=0):
        x,d,w,tilt=section_at(profile,y)
        fold=abs(tilt)*(.46*m.sin(3*a*s+29*y)+.22*m.cos(5*a*s-12*y))
        ease=max(0,(y-1.492)/.225)**2
        return V((x+(d+fold+h)*m.cos(a),y+tilt*m.cos(a*s-.46),z-s*.059*ease+(w+fold+h)*m.sin(a)))
    return puff,profile,point


def sleeve(i,s,side):
    z=.244*s
    lift=.034*i
    bind(f'Suit{i}',armhole(side))
    puff,profile,point=sleeve_pattern(i,s)
    def dye(t,u):
        base=puff[round(t*(len(puff)-1))][-1]
        a=m.tau*u*35/36
        shadow=.22*max(0,-s*m.sin(a))+.1*m.cos(4*a-.8*s)**8
        return tint(tint(base,'694d8b',i*.42),'17161e',shadow)
    surface([[point(y,m.tau*j/36) for j in range(36)] for y,*_ in profile],dye,True)
    if i:
        for y,thickness in [(1.571,.029),(1.607,.007)]:
            def band(t,u):
                a=m.tau*u
                return point(y+thickness*t+.023*s*m.sin(a),a,.0035)
            patch(band,'282338' if thickness>.01 else 'ceb8ed',3,60,LEATHER)
        p=point(1.611,1.4*s,.005)
        ball('bda4d8',*p,.012,.012,.005,10)
    for a in (.79,.846):
        path=[point(y,a*s+.1*s*m.sin(12*y),.0016) for y,*_ in profile[1:-1]]
        curve('302e35' if not i else '433652',path,[.0016]*len(path),n=5)
    # A turned, rib-knit cuff with a narrow reveal on its inside edge.
    y=1.259+lift
    def cuff(t,u,h=0):
        a=m.tau*u
        r=.056+.015*t+.0014*m.cos(a*20)+h
        return V((r*m.cos(a),y+.052*t-.007*m.cos(a)*(1-t),z+(r-.002)*m.sin(a)))
    cut(cuff,lambda t,u:tint('14141a',('454349','76618b')[i],.5+.42*m.cos(m.tau*20*u)),
        rows=3,cols=80,depth=lambda t,u:cuff(t,u,-.009),outline=.52)
    for t in (0,1):
        curve(ink if not i or not t else 'b69ad3',[cuff(t,k/40) for k in range(41)],[.003]*41)


def armhole(side):
    upper,lower=side+'UpperArm',side+'LowerArm'
    def weights(x,y,z):
        if y<1.416:
            return blend(lower,upper,y,1.27,1.416)
        # Anchor the gusset and the innermost part of the tape to the chest.
        return blend('Chest',upper,abs(z)+.92*max(0,1.57-y)-.38*max(0,y-1.68),.177,.276)
    return weights


def chevron(width,t):
    # Both pattern pieces are chalked from one datum, including the thickness
    # of the woven tape. Keep the top edge below the crown of the sleeve.
    return 1.425+.622*width+.028*t


def jacket_weights(x,y,z):
    # Carry the open front past the belt with the spine. Let the skirt
    # hand off directly to each thigh instead of untwisting twice at the hip.
    chest=blend('Spine','Chest',y,1.124,1.457).get('Chest',0)
    hips=blend('Spine','Hips',y,1.32,.798).get('Hips',0)
    w={'Chest':chest,'Spine':(1-chest)*(1-hips),'Hips':(1-chest)*hips}
    return {k:v for k,v in w.items() if v>0}


# The neck and sternum stay at the same depth for either pendant.
shirt=[(1.132,-.012,.098,.15),(1.158,-.012,.116,.168),(1.165,-.012,.123,.176),
       (1.181,-.011,.133,.179),(1.208,-.009,.143,.18),(1.244,-.006,.15,.177),
       (1.278,-.006,.138,.164),(1.323,-.005,.14,.165),(1.418,-.005,.146,.18),
       (1.523,-.006,.152,.196),(1.6,-.011,.151,.203),(1.667,-.015,.14,.205),
       (1.714,-.018,.115,.17),(1.746,-.017,.078,.094)]


def inner(i):
    # The tucked lining follows the belt rather than the free skirt.
    def tucked(x,y,z):
        if y<1.27:
            return blend('Hips','Spine',y,1.158,1.27)
        return blend('Spine','Chest',y,1.27,1.448)
    bind(f'Suit{i}',tucked)
    angles=[k*m.tau/56 for k in range(56)]
    def cloth(y,a,h=0):
        ease=.004*m.sin(41*y-3*a)*m.exp(-((y-1.222)/.046)**2)
        return V(on_loft(shirt,y,0,a,h+ease))
    rim=[cloth(1.683+.05*(1-max(0,m.cos(a))),a) for a in angles]
    rows=[[cloth(y,a) for a in angles] for y,*_ in shirt[:-3]]
    colors=['a1a8b9','fffaf2',milk,'e9e9ea','fffef9','e5e7ee',milk,'fffcf8',milk,milk,milk,'fffaf0']
    surface(rows+[rim],[tint(c,'9b8eb7',.63*i) for c in colors],True,caps=False,finish=FABRIC if i else PORTRAIT)
    # Roll the clavicle down to a shallow notch between the two cords.
    neck=[V((-.016+.052*m.cos(a),1.774,.055*m.sin(a))) for a in angles]
    hollow=[p.lerp(q,.46)-Y*(.013*max(0,m.cos(a))**9) for a,p,q in zip(angles,rim,neck)]
    surface([rim,hollow,neck],['f1c0ae','ffe2cf','f5ccbb'],True,finish=PORTRAIT,caps=False)
    curve('24232a' if not i else '292335',rim+[rim[0]],[.008]*(len(rim)+1))
    # Directional compression folds at the tuck, clear of the pendant.
    for y,s,w in [(1.202,1,.022),(1.412,-1,.032)]:
        def fold(t,u):
            return cloth(y+.051*t+w*u*(1-t),s*(-.76+1.18*t),.0028)
        patch(fold,lambda t,u:tint(('c0cadc','776b89')[i],('eaeef8','afa3c7')[i],u),14,3,PORTRAIT)
    if i:
        # Diagonal placket on the plum wrap, separate from the outer lapel.
        def facing(t,u):
            return cloth(1.155+t*.437,-.68+1.38*t+.166*u,.004)
        cut(facing,'382e4c',depth=(-.008,0,0),rows=24,cols=4,outline=0)
        curve('c6aadd',[facing(k/24,0) for k in range(25)],[.0023]*25)
        for j in range(3):
            ball('d3b6d8',*facing(.32+.105*j,.5),.005,.007,.007,8)
    else:
        for k in range(3):
            def tab(t,u):
                return cloth(1.238+.047*k+.055*u+.028*t,.413-1.03*u,.007)
            cut(tab,'29282e',depth=(-.007,0,0),rows=3,cols=16,reverse=True,outline=0)
            for t in (.1,.9):
                curve('44414a',[tab(t,j/16)+X*.001 for j in range(17)],[.0012]*17,n=4)


def coat(i,s,side):
    # The split starts just below the hip. Each front skirt rides its own
    # thigh, leaving the back free to swing without pulling across a bent knee.
    pattern=[(1.025,-.013,.216,.245,.743),(1.117,-.011,.215,.231,.658),(1.164,-.009,.206,.223,.635),
             (1.222,-.009,.177,.201,.665),
             (1.308,-.01,.163,.19,.552),(1.39,-.009,.166,.202,.505),(1.514,-.008,.175,.22,.358),
             (1.63,-.013,.167,.219,.318),(1.68,-.018,.159,.212,.317),(1.72,-.017,.133,.179,.433),
             (1.754,-.018,.092,.139,.72)]
    split=.305
    def hem(u):
        v=u/split
        # Lift the free-hand side between the zipper and the vent so the
        # folded edge clears the palm as the thigh turns into a stride.
        arc=.012 if s<0 else -.036
        return .675+.09*v*v+arc*m.sin(m.pi*v)-i*.061
    def fishtail(u):
        v=(u-split)/(1-split)
        # Carry a shallow fold across the hem without separating the centre
        # seam or changing the cut at the thigh vent.
        fold=(.014+.009*i)*m.sin(m.pi*v)**2*m.sin(m.tau*v-.6*s)
        return .779-.029*v*(2-v)-i*(.135+.188*m.sin(.5*m.pi*v)**2)+fold
    def flute(v):
        return m.cos(m.tau*(2*v-.31))*(1-v**4)**2
    def cloth(y,u,h=0,skirt=True):
        x,d,w,opening=section_at(pattern,y)
        # A continuous bias cut below the seat keeps the facing and hem
        # smooth where the longer back crosses several different heights.
        fall=max(0,1.025-y)
        x-=fall*(.04+.32*fall)
        d+=fall*(.126+.195*fall)
        w+=fall*(.211+.32*fall)
        opening+=.25*fall
        drop=max(0,(1.12-y)/.48)
        turn=.34*m.exp(-((y-1.052)/.18)**2)
        a=opening+(m.pi-opening)*u+s*turn*(1-u)**2
        # Let the facing cover the bound ends of the hood.
        d+=.019*m.exp(-((y-1.653)/.057)**2-((a-.51)/.39)**2)
        pleat=(.021*drop+.003)*m.sin(6*a+.6+drop*2)*m.sin(m.pi*u)
        if not skirt and y<1.124:
            v=(u-split)/(1-split)
            vent=blend('waist','vent',y,1.124,.813).get('vent',0)
            # The sword side sweeps back clear of the hand; on the other
            # side the vent opens towards the front leg.
            a+=vent*(.49 if s>0 else -.16)*(1-v)
            if s>0:
                w-=.035*vent*i
            # Ease the vent over the raised thigh trim. The leading edge
            # turns with the leg, while the sword side hangs behind it.
            ease=blend('edge','back',v,0,.22).get('edge',0)
            ease*=m.exp(-((y-.902)/.098)**2)
            w+=ease*vent*(.035*i if s>0 else .032)
            pleat=pleat*(1-vent)+vent*.018*flute(v)
            # Roll the long tip under instead of holding it straight out
            # behind the runner. The lining and topstitch follow the roll.
            x+=.054*i*max(0,(.65-y)/.223)**2*m.sin(.5*m.pi*v)**2
        p=V((x+(d+h+pleat)*m.cos(a)-i*drop*.032*u,y,s*(w+h+pleat)*m.sin(a)))
        if skirt and y<1.124:
            # Fit the free ends around the individual thighs rather than a
            # single oval: each leg can yaw almost a quarter turn on its own.
            t=blend('waist','hem',y,1.124,.892).get('hem',0)
            # Extra fullness in the bias around the right hip preserves the
            # drape across the outward rotation of the sword-side knee.
            radius=m.hypot(p.x,s*p.z-.105)
            start=m.atan2(s*p.z-.105,p.x)
            end=(-1.012+2.308*u/split) if s>0 else (-.59+2.315*u/split)
            angle=start+(end-start)*t
            flex=m.sin(m.pi*t)
            angle+=flex*(.137 if s>0 else .106)*(1-u/split)
            # Spread the outer corner, rolling the last fold back to reveal
            # the lining. Keep the zipper on a quieter, straighter grain.
            v=u/split
            fan=max(0,(.979-y)/(.979-hem(u)))**1.55
            if s<0:
                # Take in the panel along the free hand's sweep over the
                # thigh, releasing the flare at the zipper and the vent.
                fan*=.025+.75*max(0,1-v/.56)**2+.84*v**9
            gather=.004*t*m.sin(7*angle+5*y)+.013*fan*flute(v)
            r=radius*(1-t)+(.127+h+gather)*t+(.036 if s>0 else .008)*flex
            r+=fan*(.038+.04*v)
            p=V((r*m.cos(angle)-.036*fan*v**3,y,s*(.105+r*m.sin(angle)+fan*(.064+.016*v))))
        return p
    def dye(t,u):
        shadow=.085+.23*m.sin(m.pi*u*4)**8+.23*m.exp(-((t-.23)/.065)**2)+.19*(u<.028)
        return tint(('484649','574468')[i],('151418','201c30')[i],shadow)
    def front(x,y,z):
        if y>=1.124:
            return jacket_weights(x,y,z)
        w=jacket_weights(x,y,z)
        amount=blend('hips','leg',y,1.124,.892).get('leg',0)
        if not amount:
            return w
        return {side+'UpperLeg':amount,**{b:v*(1-amount) for b,v in w.items() if amount<1}}
    def rear(x,y,z):
        if y>=1.124:
            return jacket_weights(x,y,z)
        drop=blend('Hips','tail',y,1.124,.897).get('tail',0)
        # Broaden the crossover towards the free edge so the staggered
        # motion rolls across the folds rather than hinging at the seam.
        # Keep both coat bones out of the thigh blend until the hip has
        # released the skirt, within the four influences per vertex.
        span=.127+.121*blend('seat','edge',y,.897,.45).get('edge',0)
        right=blend('left','right',z,-span,span).get('right',0)
        # The leading vent shares the thigh's swing; keep the centre seam
        # and trailing edge on the free coat bones throughout the stride.
        lead=blend('back','vent',x,-.35,-.035).get('vent',0)
        vent=lead*blend('centre','outer',z,-.13,-.235).get('outer',0)*.5*drop
        w={'RightCoat':right*(drop-vent),'LeftCoat':(1-right)*(drop-vent),side+'UpperLeg':vent}
        for bone,v in jacket_weights(x,y,z).items():
            w[bone]=v*(1-drop)
        return {k:v for k,v in w.items() if v>0}
    for face in (False,True):
        bind(f'Suit{i}',front if face else rear)
        def panel(t,v,h=0):
            u=v*split if face else split+(1-split)*v
            bottom=hem(u) if face else fishtail(u)
            y=1.754-1.05*t if t<.6 else 1.124+(bottom-1.124)*((t-.6)/.4)
            # The two pieces meet on a common grainline up to the vent.
            return cloth(y,u,h,face)
        def pigment(t,v):
            u=v*split if face else split+(1-split)*v
            fold=flute(v)*max(0,(t-.65)/.35)
            return tint(dye(t,u),('73727c','9375ae')[i] if fold>0 else ink,abs(fold)*.32)
        cols=30 if face else 48
        lining=('242329','392d4c')[i]
        cut(panel,pigment,rows=65,cols=cols,reverse=s>0,depth=lambda t,u:panel(t,u,-.011),
            lining=lining,outline=.72)
        # Turn the face cloth inside the lining at the cut edge. The folded
        # return and the topstitch follow the same grain on both layers.
        def facing(t,v):
            return panel(.968+.032*t,v,-.013)
        patch(facing,lambda t,v:tint(lining,('494952','735d8c')[i],.28+.58*t),3,cols)
        for edge,r,color in [(1,.0034,ink),(.985,.0018,('85838d','bca3d3')[i])]:
            curve(color,[panel(edge,j/cols,.0018) for j in range(cols+1)],[r]*(cols+1),n=6)
        curve(ink,[panel(.6+.4*j/20,int(face)) for j in range(21)],[.003]*21,n=6)
        if not face:
            # Centre-back box pleat and storm yoke.
            for u in (.804,.819):
                pts=[panel(j/65,u,.0016) for j in range(66)]
                curve(('606067','927da9')[i],pts,[.0014]*66,n=5)
            def yoke(t,u):
                return cloth(1.431+.165*t,1-.19*t*u,.006)
            patch(yoke,('303035','40314f')[i],10,16)
            curve(('9997a1','c3abd9')[i],[yoke(k/15,1) for k in range(16)],[.0025]*16)
            if i:
                patch(lambda t,u:panel(.93+.018*t,u,.003),'8e759e',3,cols)
    bind(f'Suit{i}',front)
    # Princess seam with its angular return and a parallel row of topstitch.
    def piping(offset):
        path=[(1.724,.139),(1.644,.217),(1.39,.228),(1.318,.098),(1.116,.091),(.89,.093),(hem(.1),.1)]
        pts=[]
        for (y,u),(height,v) in zip(path,path[1:]):
            pts.extend(cloth(y+(height-y)*k/10,u+offset+(v-u)*k/10,.003) for k in range(10))
        return pts+[cloth(hem(.1+offset),.1+offset,.003)]
    for offset,r,c in [(0,.0027,('86858c','c1acd8')[i]),(.014,.0013,('56565d','957ea8')[i])]:
        pts=piping(offset)
        curve(c,pts,[r]*len(pts),n=6)
    for j in range(2):
        def mark(t,u):
            v=.031+.048*u*(1-t)
            return cloth(hem(v)+.027+.049*j+.036*t,v,.004)
        patch(mark,'64626b' if not i else 'b8a4cb')
    # Zipper tape follows the curved cut, rather than spanning the opening.
    def tape(t,u,h=.003):
        v=u*(.038 if not i else .067)
        return cloth(1.696+(hem(v)-1.696)*t,v,h)
    patch(tape,('28272e','302441')[i],80,5,LEATHER)
    for u,r,c in [(0,.004,ink),(.83,.0014,('64636a','c5a7d2')[i])]:
        curve(c,[tape(k/80,u,.004) for k in range(81)],[r]*81,n=6)
    if not i:
        for j in range(76):
            y=.68+.0128*j
            a,b=cloth(y,0,.005),cloth(y,.012,.005)
            tube('716e77',a,b,.0025,4)
        if s>0:
            # The slider is parked at the stop. Its bail and hollow pull
            # inherit the skirt's skinning, including during the full split.
            bind(f'Suit{i}',front,METAL)
            p=cloth(.709,.006,.008)
            ball('95939d',*p,.012,.017,.011)
            curve('b9b8c0',[p+V((.014+x,y,z)) for x,y,z in [(0,0,0),(.003,-.009,-.006),(.005,-.035,-.006),
                  (.004,-.04,0),(.005,-.035,.006),(.003,-.009,.006),(0,0,0)]],[.003]*7)
            bind(f'Suit{i}',front)
        def flash(t,u):
            angle=.437*u
            p=cloth(1.54,angle)
            for _ in range(2):
                p=cloth(chevron(abs(p.z),t),angle,.0045)
            return p
        patch(flash,milk,4,36,PORTRAIT)
        # Keep the rear tape continuous across the armhole. Sample the
        # sleeve and yoke edges with the same weights on both sides of
        # the gusset so the sword arm cannot pull the two strips apart.
        _,_,point=sleeve_pattern(i,s)
        def band(t,u):
            a=s*(-1.05+(m.pi+.83)*u)
            rear=max(0,-m.cos(a))
            height=chevron(abs(point(1.609,a).z),t)+.004*m.cos(a)
            height+=rear*(.013 if s<0 else -.01)
            return point(height,a,.0036+.003*rear)
        def stripe(t,u):
            return cloth(1.544-.079*u+.028*t,.692+.308*u,.0048)
        def gusset(t,u):
            return band(t,1).lerp(stripe(t,0),u)-X*(.004*m.sin(m.pi*u))
        sleeve_weights=armhole(side)
        def bias(x,y,z):
            return sleeve_weights(x,max(y,1.57) if x<0 else y,z)
        bind(f'Suit{i}',bias)
        patch(band,milk,4,48,PORTRAIT)
        patch(gusset,milk,4,10,PORTRAIT)
        patch(stripe,milk,4,24,PORTRAIT)
    else:
        def lapel(t,u,h=.008):
            return cloth(1.704-.386*t-.083*u*(1-t),.014+(.164-.151*t)*u,h+.009*m.sin(u*m.pi))
        cut(lapel,lambda t,u:tint('6f5583','473755',u),depth=lambda t,u:lapel(t,u,.001),
            rows=20,cols=10,reverse=s>0,lining='2b233c',outline=.45)
        curve('d7b8de',[lapel(j/20,.95,.01) for j in range(21)],[.0024]*21)
    bind(f'Suit{i}',front,METAL)
    for p in (cloth(1.316,.09,.006),cloth(1.627,.047,.009)):
        ball(('24232a','41364e')[i],*p,.008,.011,.011,10)
        ball(('83818b','cfb1d8')[i],*(p+X*.005),.005,.007,.007,10)


def hood(i):
    bind(f'Suit{i}','Chest')
    # The bias-bound mouth turns away from the neck, then gathers into
    # the back pouch. Keep the top of the facing clear of the jaw.
    def wall(t,u,h=0):
        a=.586+(m.tau-1.172)*u
        back=(1-m.cos(a))*.5
        y=1.623+.112*t+.141*t*back-.036*m.cos(a)-(.06+.034*i)*back*(1-t)
        x=-.029-.025*t-.014*i*back
        fold=m.sin(m.pi*t)
        d=.184-.018*t+.041*fold+h
        w=.144+.022*t+.026*fold+.008*i+h
        # Cut a scoop at the nape and let the upper facing roll back out
        # over the pouch. Leave the sewn lower edge and front ties in place.
        roll=t*t*max(0,(back-.1)/.9)
        y-=.075*roll*back
        x-=.04*roll
        w+=.032*roll
        return V((x+d*m.cos(a),y,w*m.sin(a)))
    cut(wall,lambda t,u:tint(('222125','37294c')[i],('474549','6a5480')[i],m.sin(t*m.pi)),
        depth=lambda t,u:wall(t,u,-.016),rows=18,cols=60,lining=('151419','292037')[i])
    for t,r,color in [(1,.006,ink),(.944,.0018,('63616a','c7acce')[i]),(.915,.0013,('48474e','9378a4')[i])]:
        curve(color,[wall(t,k/60,.002) for k in range(61)],[r]*61)
    for s in (-1,1):
        pts=[wall(k/18,.5+s*(.067+.041*max(0,k/9-1)),.003) for k in range(19)]
        curve(('777580','b295c9')[i],pts,[.002]*19)
        curve(ink,[wall(k/18,(s+1)/2) for k in range(19)],[.006]*19)
    patch(lambda t,u:wall(.81+.19*t,.467+.066*u,.004),('29282e','483758')[i],5,10,LEATHER)
    patch(lambda t,u:wall(.862+.039*t,.478+.044*u,.005),('b6b6c1','dac0e0')[i],2,8)


def base_top():
    # Fit the ribbing to the waistband and roll the dark return into the seat.
    def fit(x,y,z):
        if y<1.122:
            leg=blend('leg','Hips',y,.909,1.122).get('leg',0)
            right=min(1,max(0,.5+z/.136))
            return {'RightUpperLeg':leg*right,'LeftUpperLeg':leg*(1-right),'Hips':1-leg}
        return blend('Hips','Spine',y,1.128,1.37) if y<1.37 else torso(x,y,z)
    bind('BaseTop',fit)
    knit=[(1.003,-.009,.086,.142),(1.042,-.009,.134,.201),(1.082,-.01,.134,.196),
          (1.123,-.011,.131,.19),(1.154,-.012,.134,.187),(1.181,-.012,.143,.185),
          (1.222,-.012,.151,.181),(1.28,-.013,.14,.167),(1.33,-.01,.133,.156),
          (1.406,-.007,.138,.17),(1.495,-.005,.145,.186),(1.564,-.008,.149,.197),
          (1.631,-.01,.144,.208),(1.688,-.014,.137,.201),(1.724,-.015,.12,.162),
          (1.746,-.012,.092,.104),(1.765,-.015,.071,.077),(1.77,-.015,.053,.055)]
    loft(['181924','20212e','21222e','292a36','30303a','292a34','292a34','31313b','30303c','333440',
          '373842','40404a','41414c','363742','353644','222430','292b35','181921'],knit,n=48,outline=.65)
    for y in (1.114,1.122,1.747,1.761):
        curve('545564',[on_loft(knit,y,0,m.tau*k/48,.0015) for k in range(49)],[.0018]*49,n=5)
    for s,side in ((1,'Right'),(-1,'Left')):
        bind('BaseTop',fit)
        def panel(t,u):
            a=s*(.88+.32*t+.83*u)
            return on_loft(knit,1.122+.511*t,0,a,.002)
        patch(panel,lambda t,u:tint('20222d','30313e',.4+.32*m.sin(11*u)),18,12)
        for u in (0,1):
            curve('565765',[panel(k/18,u) for k in range(19)],[.0018]*19,n=5)
        z=.244*s
        # Cross the forearm below its shaded end cap. Carry its reflected
        # light around the elbow, then fade into the short sleeve's shadow.
        bind('BaseTop',armhole(side),PORTRAIT)
        arm=[(1.275,-.002,.049,.043),(1.336,-.009,.0515,.0465),
             (1.409,0,.049,.046),(1.445,.002,.052,.047),
             (1.486,.004,.055,.05),(1.518,.003,.055,.05),(1.556,-.003,.042,.038)]
        def complexion(t,u):
            bounce=m.cos(m.tau*u*16/15-.66*s)
            light=(.23,-.18,.24,.44,.37,.06,-.24)[round(t*6)]
            return tint(tint(blush,skin,light+.73*bounce),shadow,max(0,(t-.69)/.31))
        rows=[[on_loft(arm,y,z,m.tau*j/16) for j in range(16)] for y,*_ in arm]
        surface(rows,complexion,True,caps=False)
        bind('BaseTop',armhole(side))
        cap=[(1.493,.003,.062,.059),(1.506,.003,.064,.061),(1.543,0,.066,.061),
             (1.593,-.003,.068,.063),(1.645,-.004,.071,.065),(1.672,-.006,.069,.063),
             (1.692,-.007,.061,.053),(1.707,-.006,.044,.036),(1.716,-.006,.016,.014)]
        rows=[[on_loft(cap,y,z-s*.057*max(0,(y-1.561)/.155)**2,m.tau*j/32) for j in range(32)] for y,*_ in cap]
        surface(rows,['181922','292a36','30313d','373841','353642','393945','3e3f4b','363743','2e2f3b'],True,outline=.46)
        for y in (1.506,1.514):
            curve('565865',[on_loft(cap,y,z,m.tau*k/32,.002) for k in range(33)],[.0015]*33,n=5)


def collar(i):
    bind(f'Collar{i}','Chest',LEATHER)
    # Both cords clear the rolled shirt binding before converging at the bail.
    y=1.566-.04*i
    for s in (-1,1):
        pts=[(-.064,1.751,s*.075),(.039,1.741,s*.094),(.085,1.716,s*.087),
             (.111,1.687,s*.073),(.132,1.654,s*.055),(.145,1.628-i*.016,s*.039),
             (.15,1.611-i*.035,s*.021),(.154,y+.028,0)]
        curve(('1a191d','393451')[i],pts,[.0039]*len(pts),LEATHER)
        a,b=map(V,pts[-2:])
        curve('7d8999',[a.lerp(b,t) for t in (.41,.45,.7,.73)],[.004,.0048,.0048,.004],METAL)
    bind(f'Collar{i}','Chest',METAL)
    loop=[(.155+.003*m.sin(a),y+.025+.008*m.cos(a),.004*m.sin(a)) for a in (m.tau*k/16 for k in range(17))]
    curve('87909c',loop,[.0024]*17,METAL)
    shape=[(-.03,.018),(.03,.018),(0,-.035)] if not i else [(0,.022),(.022,-.003),(0,-.04),(-.022,-.003)]
    def rim(scale,x):
        return [V((x+.003*i,y+h*scale,z*scale)) for z,h in shape]
    # Independent facets keep hard edges at the polished silver bezel and
    # around the table. The blue stone sits in the lip, not on top of it.
    rings=[rim(scale,x) for scale,x in [(.93,.149),(1,.153),(1,.158),(.93,.16),(.83,.16),(.79,.158)]]
    for k in range(len(shape)):
        surface([[r[k-1],r[k]] for r in rings],['262e46','36384d','5b647a','edf7ff',
                '8f9aae' if k!=1 else 'ecfcff','364962'],outline=0)
    def facet(points,colors):
        current.faces.append(tuple(current.point(v,influences(*v),c,CRYSTAL,0) for v,c in zip(points,colors)))
    inner=[v+V((0,.002,.003)) for v in rim(.37,.17)]
    outer=rings[-1]
    dark,blue,ice,glint=('116ca8','25bdf6','91edff','f4ffff') if not i else ('41349f','5772ff','75e5ff','e4ecff')
    for k in range(len(shape)):
        facet([outer[k-1],inner[k-1],outer[k]],[(dark,glint,blue,blue)[k],ice,(blue,ice,dark,dark)[k]])
        facet([outer[k],inner[k-1],inner[k]],[(dark,ice,dark,blue)[k],(blue,glint,ice,ice)[k],blue])
    facet(inner[::-1],[blue,ice,glint,blue][:len(inner)])
    facet(rings[0],[dark]*len(shape))
    if i:
        # Fold the two unequal ends around the hood. Each has its own dark
        # reverse and mitred silk border; neither is a camera-facing ribbon.
        bind('Collar1',lambda x,y,z:blend('Chest','Scarf',x,-.18,-.34))
        for k in (0,1):
            def streamer(t,u):
                fold=m.sin(m.pi*u)
                reach=t*(.456-.127*k)
                tail=V((-.13-reach+.035*u*t,
                        1.784-(.106+.061*k)*t-.022*k+.029*m.sin(6*t+k)+(.055-.009*k)*u,
                        .111+.09*t+.053*m.sin(4*t)+.029*u-.034*k+t*.018*fold*m.sin(6*t+1)))
                # Gather each end into the side of the wrap, then fan it out
                # over the bound hood edge before the free tail takes over.
                p=reach/.142
                if p>=1: return tail
                root=V((-.048+.031*k+.021*u-.049*p-.168*p*p,
                        1.75-.007*k+(.01+.012*p)*u+.208*p-.17*p*p,
                        .09+.003*k+.316*p-.164*p*p+.01*p*u))
                a=max(0,(p-.52)/.48)
                return root.lerp(tail,a*a*(3-2*a))
            def indigo(t,u):
                return tint('252043',('645897','8774b6')[k],.39+.35*m.sin(5*t+u*4)+.21*m.cos(u*9))
            cut(streamer,indigo,rows=28,cols=10,depth=(0,.001,-.005),lining='302b50',reverse=True,outline=.4)
            for a,w in [(.87,.012),(.904,.035)]:
                patch(lambda t,u:streamer(a+w*t,u)+Z*.0015,'b6b5e3',3,10)
        bind('Collar1','Chest')
        for k in range(2):
            def wrap(t,a,d=0):
                r=.119-.012*k+.013*m.sin(m.pi*t)-.013*t+d
                return (-.012+r*m.cos(a),1.696+.027*k+.053*t+.008*m.sin(a+1.9*k)-.019*m.cos(a),
                        (.004+r)*m.sin(a))
            cut(lambda t,u:wrap(t,u*m.tau),lambda t,u:tint('29233f','695b98',.86*m.sin(t*m.pi)+.1*m.cos(u*13)),
                depth=lambda t,u:wrap(t,u*m.tau,-.015),rows=8,cols=48,lining='211e36',outline=.38)
        curve('8679a7',[wrap(.76,k*m.tau/48,.001) for k in range(49)],[.0016]*49)


def body():
    bind('Body',lambda x,y,z: blend('Neck','Head',y,1.819,1.89) if y>1.813 else blend('Chest','Neck',y,1.731,1.811),PORTRAIT)
    loft([blush,blush,'f8d3c1','f5ccbb','e7aea0','cf9088',shadow],[
         (1.642,.001,.103,.113),(1.705,-.008,.083,.092),(1.752,-.014,.064,.07),
         (1.779,-.016,.058,.061),(1.806,-.018,.057,.06),(1.841,-.019,.06,.063),
         (1.894,-.013,.069,.07)],n=32)
    sides=[(1,'Right'),(-1,'Left')]
    for s,side in sides:
        forearm(s,side)
    build_portrait(bind, surface, loft, ball, line, tube, ridge)
    base_top()
    base_legs()
    for i in (0,1):
        trouser_seat(i,{s:legs(i,s,side) for s,side in sides})
        inner(i)
        for s,side in sides:
            boots(i,s,side)
            sleeve(i,s,side)
            coat(i,s,side)
        hood(i)
        collar(i)


def weapon(i):
    bind(f'Blade{i}','Grip',LEATHER)
    tip,rise=((1.551,.151),(1.44,0))[i]
    def p(x,y=0,z=0):
        return V((x,.975+y+max(0,x-.125)*rise/(tip-.125),.244+z))
    # The leather splice spirals behind the palm. The winding pitch stays
    # constant; clip the first and last turn under the steel ferrules.
    tube('111215',p(-.211),p(.116),.0198,16)
    for j in range(12):
        def winding(t,u):
            x=-.207+.027*(j+u)+t*.025
            r=.0207+.0008*m.sin(t*m.pi)
            return p(x,r*m.cos(u*m.tau),-r*m.sin(u*m.tau))
        patch(winding,lambda t,u:tint('17181b',('303034','393449')[i],m.sin(t*m.pi)),4,16,LEATHER)
    bind(f'Blade{i}','Grip',METAL)
    def lathe(profile):
        rows=[[p(x,r*m.cos(a),-r*m.sin(a)) for a in (m.tau*j/12 for j in range(12))] for x,r,c in profile]
        surface(rows,[c for x,r,c in profile],True,outline=0)
    lathe([(-.23,.023,'23282a'),(-.207,.025,'40474d'),(-.201,.024,'14161a'),(-.198,.022,'656d74')])
    lathe([(.097,.022,'22252a'),(.101,.024,'545f65'),(.111,.024,'192025'),(.116,.024,'4a5558'),(.13,.019,ink)])
    # One offset peak is the rear landmark used for wardrobe framing.
    def triangle(a,b,c,colors):
        current.faces.append(tuple(current.point(v,influences(*v),paint,METAL,0) for v,paint in zip((a,b,c),colors)))
    peak=p(-.255385,.00216,.0027)
    ring=[p(-.226,.027*m.cos(k*m.pi/4),-.028*m.sin(k*m.pi/4)) for k in range(8)]
    for k in range(8):
        triangle(peak,ring[k],ring[k-1],['6b777c','333d42','21272c'])
    def plate(poly,depth,face,edge='101519',finish=METAL,bevel=.002):
        # Convex panels with a narrow bevel of uniform width. These span the
        # blade only where there is real metal; the vents remain open through Z.
        verts=[p(x,y) for x,y in poly]
        if sum(q.cross(r).z for q,r in zip(verts,verts[1:]+verts[:1]))<0:
            verts.reverse()
        inset=[]
        for j,q in enumerate(verts):
            a=(verts[j-1]-q).normalized()
            b=(verts[(j+1)%len(verts)]-q).normalized()
            inset.append(q+(a+b).normalized()*min(.006,bevel/max(.2,((a-b)*.5).length)))
        rows=[[q+Z*z for q in v] for v,z in [(inset,depth),(verts,depth-bevel),(verts,bevel-depth),(inset,-depth)]]
        surface(rows,[face,edge,edge,face],True,finish=finish,outline=0)
    def screw(x,y,d):
        for s in (-1,1):
            tube('101820',p(x,y,s*(d-.001)),p(x,y,s*(d+.001)),.007,10)
            tube('848c8d',p(x,y,s*(d+.001)),p(x,y,s*(d+.002)),.005,8)
            line('262c31',[p(x+a,y+a*.61,s*(d+.002)) for a in (-.0037,.0037)],.001)
    # A narrow open truss on the long blade, opposed notched rails and a
    # central spar on the broadsword. No blade stock beneath the cutouts.
    root=(.384,.419)[i]
    if not i:
        plate([(.109,-.021),(.166,-.043),(.22,-.018),(.174,.04),(.109,.023)],.025,'262f35')
        plate([(.137,-.026),(.182,-.045),(.444,-.044),(.409,-.024),(.205,-.023)],.022,'363e40')
        plate([(.157,.016),(.207,.033),(.374,.034),(.389,.05),(.216,.054),(.172,.042)],.019,'22272b')
        plate([(.172,-.025),(.191,-.012),(.397,-.011),(.423,-.023)],.019,'474f51')
        plate([(.337,.048),(.369,.05),(.438,-.038),(.402,-.04)],.025,'1b2226')
        for j in range(3):
            x=.197+j*.049
            plate([(x,-.017),(x+.027,-.017),(x+.063,.041),(x+.036,.041)],.018,'141b20')
            plate([(x+.02,.006),(x+.032,.006),(x+.048,.032),(x+.036,.032)],.019,'188ac4','164767',CRYSTAL,.001)
        plate([(.183,-.039),(.386,-.038),(.378,-.034),(.211,-.034)],.023,'13181c',bevel=.0006)
        screw(.15,.001,.025)
        screw(.38,.008,.025)
    else:
        plate([(.11,-.023),(.161,-.044),(.212,0),(.161,.044),(.11,.023)],.027,'36414b')
        plate([(.159,0),(.225,-.012),(.429,-.01),(.458,0),(.429,.01),(.225,.012)],.017,'465053')
        for s in (-1,1):
            def rail(poly,d,c):
                plate([(x,y*s) for x,y in poly],d,c)
            rail([(.121,.019),(.226,.038),(.405,.034),(.456,.053),(.208,.059)],.021,'333e4a')
            rail([(.18,.027),(.22,.046),(.276,.046),(.249,.009),(.234,.009)],.024,'252c32')
            rail([(.339,.01),(.383,.048),(.467,.048),(.427,.011)],.024,'212830')
            rail([(.236,.04),(.352,.042),(.344,.047),(.255,.049)],.025,'65737a')
            screw(.406,.029*s,.024)
        plate([(.224,0),(.252,-.004),(.39,-.004),(.41,0),(.39,.004),(.252,.004)],.018,'63d8f1','1a456a',CRYSTAL,.0008)
        screw(.157,0,.027)

    # Grind each bevel as its own strip. The recessed blue fuller runs out
    # into plain steel before the point, with a stepped shoulder at the exit.
    if not i:
        profile=[(root,-.029,.029,.013),(.46,-.029,.029,.013),(1.12,-.029,.029,.01),
                 (1.256,-.029,.029,.01),(1.351,-.029,.026,.009),(1.43,-.026,.019,.007),
                 (1.493,-.018,.01,.004)]
        grind=[(0,0,'151b1e'),(.09,.59,'30393d'),(.22,1,'252c30'),(.68,1,'3e484a'),
               (.93,.24,'606d6d'),(.972,.12,'9aa3a3'),(1,0,None)]
    else:
        profile=[(root,-.042,.042,.015),(.488,-.043,.043,.014),(.519,-.047,.047,.014),
                 (1.05,-.047,.047,.012),(1.184,-.047,.047,.012),(1.27,-.042,.042,.011),
                 (1.294,-.036,.036,.009),(1.35,-.026,.026,.007)]
        grind=[(0,0,'cad8df'),(.036,.13,'718188'),(.186,.86,'465560'),(.255,1,'222d38'),
               (.47,1,'556570'),(.53,1,'222d38'),(.745,1,'465560'),(.814,.86,'718188'),
               (.964,.13,'cad8df'),(1,0,None)]
    for s in (-1,1):
        for (a,h,c),(b,k,_) in zip(grind,grind[1:]):
            rows=[]
            for x,lo,hi,d in profile:
                row=[p(x,lo+(hi-lo)*u,s*d*w) for u,w in ((a,h),(b,k))]
                rows.append(row if s>0 else row[::-1])
            surface(rows,[tint(c,'bac5cb',.09 if j==len(rows)-3 else 0) for j in range(len(rows))])
            triangle(rows[-1][0],p(tip),rows[-1][1],[c,c,c])
        for offset in ((-.003,) if not i else (-.014,.014)):
            end=tip-(.369 if not i else .323)
            def fuller(width,relief,color,finish):
                rows=[]
                for x,r,tilt in [(root,.67,0),(.49,1,0),(end-.074,1,0),(end,.88,1),(end+.024,.18,1)]:
                    row=[]
                    for sign in (-1,1):
                        xx=x-sign*.008*tilt
                        d=section_at(profile,xx)[2]
                        row.append(p(xx,offset+sign*width*r,s*(d+relief)))
                    rows.append(row if s>0 else row[::-1])
                surface(rows,color,finish=finish)
            scale=.61 if i else 1
            fuller(.012*scale,.00045,'10171f',METAL)
            fuller(.009*scale,.0009,'095d92',METAL)
            fuller(.006*scale,.00135,['126799','158aca','3ddfff','44ecff','2199c4'],CRYSTAL)
            fuller(.002*scale,.0018,['1591d1','3cb9ea','a9ffff','77f5ff','40bdec'],CRYSTAL)


def jog_time(frame):
    # This clip's left and right support passes last only ~3.7 source frames
    # each. Spread each pass over seven frames, then ease through recovery.
    # Keep the original 28-frame period and enter on the leading left foot.
    step, t = divmod(frame,14)
    flight = min(1,max(0,(t-8)/5))
    original = 1.54 + .52*t + (14-.52*14)*flight*flight*(3-2*flight)
    return (step*14 + original) % 28


def running_upper_body(frame):
    # Author the upper body against the retimed contacts, not the compressed
    # recovery of the source clip. Left heel forward means right shoulder forward.
    phase = m.tau*frame/28
    # The front boot reaches its apex about three frames before contact.
    swing = m.cos(phase+.62)
    impact = m.sin(2*phase-.55)

    def pose(pitch, yaw, side=0):
        return (Quaternion(Z,m.radians(yaw)) @ Quaternion(X,m.radians(side))
                @ Quaternion(Y,m.radians(pitch)))

    chest = pose(15+1.5*impact, -5+11*swing, -2*m.sin(phase))
    free = pose(-62+33*swing, 10, 10)
    carry = pose(8-15*swing, 0, -13)
    return {
        'Spine': pose(11+impact, -3+4*swing), 'Chest': chest,
        'LeftShoulder': chest, 'RightShoulder': chest,
        'Neck': pose(10+impact, -3+5*swing), 'Head': pose(4+.6*impact, -2+2*swing),
        'LeftUpperArm': pose(11+34*swing, 2, 12),
        'LeftLowerArm': free, 'LeftHand': free,
        'RightUpperArm': pose(36-17*swing, 0, -22),
        'RightLowerArm': carry, 'RightHand': carry,
    }


def jog_samples():
    # Quaternius UAL1 Standard (CC0). Read only data, never export the mannequin.
    src = Path(__file__).resolve().parents[1] / 'art_source/ual1/UAL1_Standard.glb'
    if hashlib.sha256(src.read_bytes()).hexdigest() != '69591853d817488edaa8fd9bf8fc1d821eaeaf789f8627b3cd23b41c4ed67997':
        raise ValueError('Unexpected UAL1 Standard GLB')
    scene = bpy.context.scene
    scene.render.fps = 30
    bpy.ops.import_scene.gltf(filepath=str(src),bone_heuristic='BLENDER')
    source = next(o for o in scene.objects if o.type == 'ARMATURE')
    for track in source.animation_data.nla_tracks:
        track.mute = True
    clip = bpy.data.actions['Jog_Fwd_Loop']
    source.animation_data.action = clip
    source.animation_data.action_slot = clip.slots[0]
    names = {'Hips':'pelvis'}
    for side, suffix in [('Left','_l'),('Right','_r')]:
        for target,original in [('UpperLeg','thigh'),('LowerLeg','calf'),('Foot','foot'),('Toes','ball')]:
            names[side+target] = original+suffix

    # Convert source -Y forward to +X in Blender world. Compare GLOBAL changes
    # from bind, not local Euler angles: the two rigs have different rolls,
    # spine counts, proportions and rest poses (T vs arms down).
    align = Quaternion(Z,m.pi/2)
    rest = {k:(source.matrix_world @ source.data.bones[v].matrix_local) for k,v in names.items()}
    frames = []
    for frame in range(round(clip.frame_range.y)+1):
        sample = jog_time(frame)
        scene.frame_set(int(sample), subframe=sample%1)
        rotations = {}
        for key,name in names.items():
            posed = source.matrix_world @ source.pose.bones[name].matrix
            delta = posed.to_quaternion() @ rest[key].to_quaternion().inverted()
            rotations[key] = align @ delta @ align.inverted()
        rotations.update(running_upper_body(frame))
        displacement = source.matrix_world @ source.pose.bones['pelvis'].head - rest['Hips'].translation
        frames.append((rotations,align @ displacement))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    return frames


def bake_jog(rig, frames):
    scene = bpy.context.scene
    scene.render.fps = 30
    scene.frame_start, scene.frame_end = 0, len(frames)-1
    scene.frame_set(0)
    rig.animation_data_create()
    rig.animation_data.action = bpy.data.actions.new('Jog_Fwd_Loop')
    bones = rig.pose.bones
    hips = bones['Hips']
    to_local = hips.bone.matrix_local.to_quaternion().inverted()
    last = {}
    for frame,(rotations,offset) in enumerate(frames):
        for name,q in rotations.items():
            b = bones[name]
            rest = b.bone.matrix_local.to_quaternion()
            parent = rotations.get(b.parent.name, Quaternion())
            # Pose channels are deltas in target bone coordinates. Don't key
            # limb translations or scales: those would stretch shorter links.
            local = rest.inverted() @ parent.inverted() @ q @ rest
            if name in last and local.dot(last[name]) < 0:
                local.negate()
            last[name] = local
            b.rotation_quaternion = local
            b.keyframe_insert('rotation_quaternion', frame=frame)
        # Pose location uses the target bone's rest axes, not world XYZ.
        hips.location = to_local @ (offset * (1.085/.9167))
        hips.keyframe_insert('location',frame=frame)

    # Measure the actual skinned boots, including the roll onto the toes.
    body = bpy.data.objects['Boots0']
    sole = sole_contacts
    def boots(frame, fraction=0.0):
        scene.frame_set(frame, subframe=fraction)
        deformed = body.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
        return [deformed.vertices[i].co.copy() for i in sole]

    # Account for the toes dipping between samples as the ankle rolls. Linear
    # channels here approximate glTF interpolation (normalized quaternions).
    for curve in rig.animation_data.action.layers[0].strips[0].channelbags[0].fcurves:
        for key in curve.keyframe_points:
            key.interpolation = 'LINEAR'
    samples = [boots(i) for i in range(len(frames))]
    halves = [boots(i,.5) for i in range(len(frames)-1)]
    heights = [min(v.z for v in points) for points in samples]
    # Shorter flight for this gait: damp the source's high airborne bounce.
    corrections = [.003-h if i%14 <= 7 else max(.04-h,-.42*h) for i,h in enumerate(heights)]
    for i in range(len(frames)-1):
        midpoint = min(v.z for v in halves[i]) + .5*(corrections[i]+corrections[i+1])
        minimum = .032 if 8 <= i%14 < 13 else .001
        if midpoint < minimum:
            corrections[i] += minimum-midpoint
            corrections[i+1] += minimum-midpoint
    corrections[0] = corrections[-1] = max(corrections[0],corrections[-1])

    # Track one material point over each support interval, not the changing
    # world position of the lowest point as the boot rolls from heel to toe.
    travel = {}
    for i, points in enumerate(halves):
        if i%14 < 7:
            j = min(range(len(points)),key=lambda j: points[j].z)
            travel[i] = samples[i][j] - samples[i+1][j]
    stride = sum(v.x for v in travel.values()) / len(travel)
    print('Jog: metres per cycle =', stride*(len(frames)-1))
    drift = [V((0,0,0)) for _ in frames]
    for start in (0,14):
        for i in range(start,start+7):
            delta = travel[i]
            drift[i+1] = drift[i] + V((delta.x-stride,delta.y,0))
        for i in range(1,7):
            t = i/7
            drift[start+7+i] = drift[start+7]*(1-t*t*(3-2*t))
    for frame,lift in enumerate(corrections):
        scene.frame_set(frame)
        hips.location = hips.location + to_local @ (drift[frame] + Z * lift)
        hips.keyframe_insert('location',frame=frame)
    scene.frame_set(0)


frames = jog_samples()
if actor == 'swordsman':
    body()
    weapon(0)
    weapon(1)
else:
    run_path(str(Path(__file__).with_name(actor + '.py')))['build'](SimpleNamespace(**globals()))
rig = armature()
for name, mesh in meshes.items():
    mesh.finish(name, rig)
bake_jog(rig, frames)
bpy.ops.export_scene.gltf(filepath=str(Path(__file__).with_name(actor + '.glb')),
    export_format='GLB', export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True,
    export_skins=True, export_animations=True, export_animation_mode='ACTIONS',
    export_frame_range=True, export_materials='NONE', export_yup=True)
