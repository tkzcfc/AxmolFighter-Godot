"""莉莉姆 · 羽锋。角色局部 +X 朝前，发束与面部导线用正视毫米坐标。"""
from math import atan2, ceil, cos, sin, pi, tau, exp
from pathlib import Path
from runpy import run_path


INK, MID, NIGHT = '101428', '334255', '1c293d'
LACQUER, IRIS, ICE = '4a52a3', '7788ef', '9feaff'
WHITE, PEARL, FOG = 'fffefd', 'e1ebfa', 'a5b2cb'
PINK, WINE = 'ff7297', 'a53765'
SIDES = ((1, 'Right'), (-1, 'Left'))


def build(api):
    portrait = run_path(str(Path(__file__).with_name('portrait.py')))
    face(api, portrait)
    api.bind('Body', lambda x,y,z: api.blend('Neck','Head',y,1.814,1.9)
             if y > 1.813 else api.blend('Chest','Neck',y,1.73,1.81), api.PORTRAIT)
    api.loft(['e2a08a','ffdfc9','ffddce','e49891','c67a78'],
             [(1.682,0,.084,.09),(1.75,-.008,.062,.06),(1.779,-.01,.055,.055),
              (1.84,-.013,.055,.059),(1.913,-.01,.072,.069)],n=28)
    for s, side in SIDES:
        api.forearm(s,side)
    for part in ('Body','Gloves'):
        mesh = api.meshes[part]
        # 露指手套和肤色手臂改成连续的运动护袖和封指手套。
        for j,(_,_,height) in enumerate(mesh.vertices):
            if height < 1.5:
                if mesh.finish_uv[j][0] == 1:
                    mesh.colors[j] = MID if part == 'Body' else LACQUER
                    mesh.finish_uv[j] = (.25, mesh.finish_uv[j][1])
    for i in (0,1):
        plumage(api, portrait, i)
        collar(api, i)
        lance(api, i)
        for s,side in SIDES:
            footwear(api, i, s, side)
    for i in (0,1,2):
        tunic(api, i)
        trousers(api, i)
        for s,side in SIDES:
            sleeve(api, i, s, side)


def face(a, p):
    a.bind('Face', 'Head')
    world, pen, curve = p['_world'], p['_pen'], p['_curve']

    def breadth(h):
        return 1.065+.071*exp(-((h-76)/65)**2)

    def adjust(point):
        x,y,z = point
        h = 1000*(y-1.82)
        lip = exp(-((h-42)/11)**2-(z/.033)**2)
        return (x*.965, 1.828+(y-1.82)*.97 + lip*(5*z*z-.002),
                z*(breadth(h)-.18*lip))

    def shape(rows, dye, *args, **kwargs):
        a.surface([[adjust(v) for v in row] for row in rows], dye, *args, **kwargs)

    def glaze(rows, dye, *args, **kwargs):
        def pigment(t,u):
            x,y,z = rows[round(t*(len(rows)-1))][round(u*(len(rows[0])-1))]
            flush = exp(-((y-1.906)/.017)**2-((abs(z)-.068)/.029)**2)
            return a.tint(dye(t,u),'ff958f',.51*flush)
        shape(rows,pigment,*args,**kwargs)

    # 唇角的笔刷沿用调整脸型前的毫米导线。
    expression = p['expression']
    p['_sculpt'](expression(glaze,'mouth'))
    p['_features'](shape)
    aperture = [(19,132,132),(26,140,117),(41,149,102),(57,154,100),
                (72,155,106),(84,152,121),(90,150,150)]
    # 眼睑在变形后沿竖直线合拢，脸颊越宽，同一横坐标对应的原始导线位置越靠内。
    margins = [[],[]]
    for u in range(19,91):
        for margin,h in zip(margins,curve(aperture,u)):
            margin.append((u*breadth(h),8+.97*h))
    lids = [(u,*curve(margins[0],u),*curve(margins[1],u))
            for u in sorted({v for margin in margins for v,_ in margin})]
    for s in (-1,1):
        p['_ear'](shape,s)

        def eye(u,h,lift):
            dome = max(0,1-((u-53)/37)**2-((h-128)/29)**2)
            return world(s*u,h,p['_face'](u,h)+lift+3.1*dome)

        def project(u,h,lift):
            height = (h-8)/.97
            return adjust(eye(u/breadth(height),height,lift))

        def ink(region):
            emit = expression(a.surface,region,lids,project)
            def draw(rows, dye):
                emit([[adjust(v) for v in row] for row in rows],dye)
            return draw

        white, iris = ink('white'), ink('iris')
        upper, lower = ink('upper'), ink('lower')

        # 大眼睛的深色外圈跨越眼窝，宽色带要贴合曲面，否则会盖住瞳孔与高光。
        def bands(gradient,height):
            values = [gradient[0]]
            for (lo,c),(hi,d) in zip(gradient,gradient[1:]):
                n = ceil((hi-lo)*height/4)
                values.extend((lo+(hi-lo)*k/n,a.tint(c,d,k/n)) for k in range(1,n))
                values.append((hi,d))
            return values

        def layer(center,mid,w,h,lift,gradient):
            gradient = bands(gradient,2*h)
            rails = [[] for _ in gradient]
            for j in range(41):
                t = (j/40-.5)*3.135
                u = center+w*sin(t)
                top,bottom = curve(aperture,u)
                hi,lo = min(top,mid+h*cos(t)), max(bottom,mid-h*cos(t))
                for rail,(f,_) in zip(rails,gradient):
                    rail.append(eye(u,lo+(hi-lo)*f,lift))
            iris(rails,[c for _,c in gradient])

        # 眼白直接铺到眼角；不要用椭圆端点裁切上扬的外眼角。
        palette = bands([(0,'fff4f2'),(.47,'ffffff'),(.68,'fffefe'),(.76,'dad8ec'),(1,'a0a3bf')],55)
        whites = [[] for _ in palette]
        for j in range(72):
            u = 19.1+j*70.8/71
            hi,lo = curve(aperture,u)
            for rail,(f,_) in zip(whites,palette):
                rail.append(eye(u,lo+(hi-lo)*f,.55))
        white(whites,[c for _,c in palette])
        layer(51,130,22.6,30,.97,[(0,'387c92'),(.33,'233255'),(1,INK)])
        layer(51,130,20.6,27.5,1.35,[(0,'78ddf6'),(.13,'a8ffff'),(.36,'1cc7ec'),(.64,'2374af'),(.93,'212354'),(1,INK)])
        for j in range(-6,7):
            angle = j*.22
            iris([[eye(51+sin(angle)*rx+q*w,130-cos(angle)*ry,1.66) for q in (-1,1)]
                   for rx,ry,w in [(13,15+j%3,.05),(17,21,1.35),(19,25,.04)]],['349bd6','bcffff','3899eb'])
        layer(51,133,10.3,17.6,2.05,[(0,'3183c8'),(.23,'14214a'),(.56,'101129'),(1,'11152d')])
        for u,h,r in [(51-10*s,137,5.55),(51-4*s,130,1.95),(51+10*s,113,2.55)]:
            layer(u,h,r,r*.89,2.6,[(0,'c2fbff'),(.4,'ffffff'),(1,'ffffff')])
        pen(upper,eye,[(19,132,.1),(27,142,1.9),(49,153,3.7),(72,156,5.2),
                       (84,154,5.6),(90,152,3.2),(96,159,.08)],['12182a','231931','542a42'],3.05,52)
        pen(lower,eye,[(74,108,.08),(84,121,1.3),(89,145,2.8),(90,151,2.1)],'27192f',2.35)
        pen(upper,eye,[(84,149,.12),(90,148,2),(97,151,.1)],'25162b',2.64)
        pen(lower,eye,[(35,105,.08),(51,100,.72),(65,102,.57),(76,109,.12)],'b47578',1.08)
        pen(ink('crease'),eye,[(26,150,.12),(55,163,.98),(78,164,.1)],'bc7775',1.02)
        pen(expression(shape,'brow'),eye,[(17,161,.12),(31,165,2.9),(65,177,3.3),(88,173,.07)],['70334c','8d3856',WINE],1.13)
        for j in range(3):
            u = 60+6*j
            pen(shape,eye,[(u,82+j,.12),(u+3,85+j,.88),(u+6,89+j,.12)],'f7ac9f',.75,6)


def plumage(a, p, i):
    """封闭梭形发片。宽面随导线转向，反光由导线横断面与高度共同决定。"""
    a.bind(f'Hair{i}','Head')
    world, curve = p['_world'], p['_curve']
    shade, middle, light = (('732e56','b34469','df6988'),('682351','a62e66','f8578e'))[i]
    def cap(rows,dye,*args,**kwargs):
        shell = [[(x*1.046,y,z*1.145) for x,y,z in row] for row in rows]
        a.surface(shell,lambda t,u:a.tint(shade,middle,t),True,outline=.45)
    p['_cap'](cap,False)

    def lock(guide, normal=(0,0,1), depth=.53, bias=0, detail=18, swing=0):
        keys = [(k,*v) for k,v in enumerate(guide)]
        normal = a.V(normal).normalized()
        points = [curve(keys,(len(keys)-1)*k/detail) for k in range(detail+1)]
        path = [a.V(v[:3]) for v in points]
        rows, colors = [], []
        for k,(point,(_,_,_,width)) in enumerate(zip(path,points)):
            tangent = (path[min(k+1,detail)]-path[max(0,k-1)]).normalized()
            across = normal.cross(tangent).normalized()
            front = tangent.cross(across)
            ring,tones = [],[]
            for j in range(16):
                q = tau*j/16
                w, f = cos(q),-sin(q)
                pos = point + max(.35,width)*(across*w+front*depth*f)
                u,h,x = pos
                ring.append(world(u,h,x))
                tone = a.tint(shade,middle,.52+.57*f+bias+.00045*min(0,h))
                tone = a.tint(tone,light,.07+.99*f+bias-.34*(k/detail)**4+.00055*min(0,h))
                if j in (9,10):
                    tone = a.tint(tone,shade,.25)
                if f > .36:
                    glint = exp(-((h-231-.0013*u*u+5*sin(.14*u))/(9+5*cos(.22*u)))**2)
                    tone = a.tint(tone,'ffb5b2',glint*(f-.12))
                    tone = a.tint(tone,'ff7792',.26*exp(-((h+287-74*w)/85)**2))
                if swing:
                    # 暗边沿着发束走，亮带只扫过外弧，不把内层也照成一片粉色。
                    t = k/detail
                    ridge = exp(-((w-.31+.24*sin(t*6+swing))/.19)**2)
                    sheen = exp(-((t-.67-.045*w-.055*swing)/.048)**2)
                    tone = a.tint(tone,shade,.24*(1-f)+.13*(1-sin(pi*t)))
                    tone = a.tint(tone,'ff999e',max(f,0)*(.18*ridge+.27*sheen))
                tones.append(tone)
            rows.append(ring)
            colors.append(tones)
        if swing:
            # 发根锁在头骨；肩下主量随胸背，防止俯身时发尾绕头骨直接切入背心。
            # 整束共享同一侧的摆骨，避免横跨中心线时权重突变。
            trail = 'LeftCoat' if guide[-1][0] > 0 else 'RightCoat'
            def drape(x,y,z):
                # 高马尾离转轴更远，过渡区要更长；中段匀速过渡，避免在颈后挤成死褶。
                t = max(0,min(1,(1.945-y)/.385 if not i else (2.1-y)/.665))
                if t < .15:
                    fall = t*t/.255
                elif t > .85:
                    fall = 1-(1-t)**2/.255
                else:
                    fall = (t-.075)/.85
                loose = max(0,min(1,(1.72-y)/.79))
                loose = loose*loose*(3-2*loose)
                tail = loose*(.053+.125*swing)
                scarf = fall*(.055+.072*swing)
                head = 1-fall*(.92-.045*swing)
                weights = {'Head':head,'Chest':1-head-tail-scarf,'Scarf':scarf,trail:tail}
                return {bone:w for bone,w in weights.items() if w>0}
            a.bind(f'Hair{i}',drape,a.PORTRAIT)
        p['_paint'](a.surface, rows, colors, True, .47 if width < 3 else .6)
        if swing:
            a.bind(f'Hair{i}','Head')

    # 后发朝后弯出肩线，再向内收束。高束款留出颈后的负空间。
    if not i:
        # 内层在腰上收窄，让外侧羽尖之间有透空，不用整片底壳封住下缘。
        lock([(0,306,-64,69),(0,167,-112,145),(0,-80,-244,127),(-11,-344,-418,143),
              (17,-572,-502,145),(29,-736,-474,97),(-12,-925,-441,1)],(0,0,-1),.43,-.25,40,.18)
        for s in (-1,1):
            def plume(guide,axis,depth,bias,swing):
                lock([(s*u,h,x,w) for u,h,x,w in guide],(s*axis,0,-1),depth,bias,40,swing)
            plume([(33,298,-72,29),(53,138,-151,62),(36,-145,-321,68),
                   (49,-492,-543,83),(43,-753,-575,72),(67,-941+32*s,-513,38),
                   (33+22*s,-1095+36*s,-468,1)],.18,.55,.03,.35)
            plume([(33,298,-72,29),(77,138,-128,62),(75,-145,-296,54),
                   (87,-453,-508,69),(135,-693,-568,57),(142,-854+38*s,-509,30),
                   (115-29*s,-998+56*s,-449,1)],.55,.53,-.035,.65)
            plume([(33,298,-72,29),(101,138,-105,62),(106,-145,-277,44),
                   (146,-419,-484,50),(191,-621,-508,46),(210,-798-47*s,-485,23),
                   (254,-880-46*s,-531,1)],1.2,.52,-.13,.46)
            lock([(s*104,252,-8,21),(s*126,109,-63,41),(s*108,-135,-244,33),
                  (s*121,-396,-404,39),(s*165,-626,-464,36),(s*167,-794,-441,18),
                  (s*142,-913+45*s,-384,1)],(s*.75,0,1),.51,.07,36,.23)
            lock([(s*123,113,-25,9),(s*127,-128,-244,18),(s*157,-384,-435,16),
                  (s*234,-576,-492,11),(s*261,-714,-469,1)],(s,0,1),.56,.21,28,.92)
            plume([(12,306,-94,18),(26,154,-195,34),(31,-128,-342,43),
                   (56,-429,-568,48),(105,-679,-613,36),(118,-836,-578,18),
                   (84,-941-25*s,-521,1)],.36,.43,.2,.74)
            plume([(51,173,-171,14),(71,-101,-316,19),(84,-357,-511,25),
                   (138,-575,-589,23),(186,-707,-573,15),(193,-851+29*s,-526,1)],.61,.48,.12,.97)
    else:
        for s in (-1,1):
            lock([(s*104,120,-36,31),(s*100,204,-96,58),(s*47,292,-146,57),(0,336,-189,8)],(s,0,-1))
        for j in range(-3,4):
            span = abs(j)
            lock([(0,327,-185,24),(j*15,350,-315,53),(j*31,218,-448,68),
                  (j*35,-112,-543+10*span,62),(j*44,-371,-534+18*span,57-3*span),
                  (j*54+21,-596+13*j*j,-466-13*j,31),
                  (j*61-13,-779+23*j*j+15*j,-529+17*j,1)],
                 (j*.4,0,-1),.91,.12-.061*span,40,.28+.21*span)
        for s in (-1,1):
            a.ball(NIGHT,-.18,2.135,s*.064,.06,.06,.036)
            a.ball(IRIS,-.183,2.135,s*.096,.039,.039,.016)
            a.ball(ICE,-.183,2.135,s*.11,.017,.025,.008)
            a.ridge(LACQUER,[(-.18,2.13,s*.082,.018),(-.28,2.206,s*.158,.043),
                              (-.32,2.248,s*.179,.001)],(1,1,0),(0,0,.48))
    # 扇状侧羽，耳前长尖鬓发。避免把侧面轮廓简化为圆形头盔。
    for s in (-1,1):
        def pair(guide,axis=(.72,0,1),**kwargs):
            lock([(s*u,h,x,w) for u,h,x,w in guide],(s*axis[0],*axis[1:]),**kwargs)
        pair([(94,242,52,28),(120,142,54,38),(119,61,77,30),(121,-11,97,18),(107,-83,123,1)],bias=-.07)
        pair([(98,206,68,18),(104,128,85,16),(106,46,101,11),(97,-33,129,1)],bias=.15,depth=.61)
        pair([(17,325,40,32),(84,331,6,52),(139,274,-44,48),(147,188,-77,32),(156,95,-117,1)],(1,0,-.51))
        pair([(10,335,44,18),(79,305,84,56),(138,263,42,58),(178,235,-31,42),
              (199,244,-96,24),(232,287,-172,1)],(.92,.5,.64),bias=.1,depth=.61,detail=28)
        pair([(19,323,107,21),(72,262,142,57),(123,207,104,51),(169,189,35,31),
              (193,190,-41,17),(216,226,-103,1)],(.8,.17,1),depth=.58,detail=26)
        pair([(41,274,134,15),(85,206,142,28),(136,171,101,23),(173,163,47,12),(201,178,-18,1)],depth=.51)
        pair([(36,305,69,31),(85,246,113,48),(110,203,102,29),(140,152,94,1)],bias=-.12)
    # 不对称额发和向后上挑的冠羽。
    lock([(12,319,84,18),(32,286,145,54),(53,232,165,47),(69,188,158,32),(93,130,149,1)],detail=28)
    lock([(14,339,62,21),(18,309,147,43),(20,249,182,46),(12,186,181,31),(-5,138,172,16),(-24,102,161,1)],depth=.51,bias=.08,detail=32)
    lock([(-6,342,63,12),(-47,294,148,33),(-63,240,181,32),(-96,199,174,19),(-140,178,127,1)],bias=.12)
    lock([(13,309,84,16),(19,355,97,25),(12,395,69,17),(-5,433,21,1)],(.4,.1,1),depth=.79,bias=.15)
    lock([(12,322,76,12),(-21,352,67,19),(-56,358,13,11),(-82,337,-27,1)],(0,1,.4))


def collar(a, i):
    name = f'Collar{i}'
    a.bind(name,lambda x,y,z:a.blend('Chest','Neck',y,1.72,1.83))
    if i == 0:
        # 三层斜褶围领。前片下垂、后片翘起，紫色衬边从下颌旁翻出。
        for k,(base,height,radius) in enumerate([(1.684,.092,.133),(1.741,.069,.139),(1.788,.049,.144)]):
            def fold(t,u):
                q = tau*u
                r = radius + .009*sin(pi*t) + .013*(t-1)
                y = base + height*t + .014*sin(q)*(-1)**k - (.031-.01*k)*cos(q)
                return (r*cos(q)-.005,y,(r+.007)*sin(q))
            palette = [[INK,NIGHT,MID,NIGHT],[INK,NIGHT,'374965',NIGHT],
                       ['282751','4851a0','6877dc','505bb9']][k]
            a.surface([[fold(j/3,h/40) for h in range(40)] for j in range(4)],palette,True,outline=.52)
        a.bind(name,'Scarf')
        for s,_ in SIDES:
            a.ridge([NIGHT,LACQUER,IRIS], [(-.11,1.79,.067*s,.017),(-.2,1.777,.106*s,.039),
                                          (-.261,1.742,.139*s,.001)],(0,1,0),(0,0,.46))
    else:
        a.loft([FOG,WHITE,PEARL,FOG,NIGHT],[(1.704,0,.133,.167),(1.75,0,.122,.145),
               (1.785,-.013,.082,.092),(1.803,-.012,.08,.09),(1.809,-.012,.057,.06)],n=32)
        for s,side in SIDES:
            a.ridge([WINE,PINK,'ed4d80',WINE],[(.122,1.684,.009*s,.013),(.122,1.709,.069*s,.046),
                     (.109,1.731,.109*s,.05),(.093,1.72,.131*s,.024)],(0,1,0),(.62,0,0))
            a.ridge([WINE,PINK,WINE],[(.132,1.697,0,.017),(.159,1.575,.036*s,.027),
                      (.16,1.485-.069*(s>0),.077*s,.001)],(0,0,1),(.28,0,0))
        a.ball(INK,.147,1.697,0,.027,.043,.036)
        a.ball(ICE,.166,1.697,0,.019,.032,.024)


def tunic(a, i):
    name = 'BaseTop' if i == 2 else f'Suit{i}'
    # 下摆保持与上衣同向；两腿分向转身时，不能在腰部把前片拧到身侧。
    a.bind(name,lambda x,y,z:a.blend('Spine','Chest',y,1.37,1.54))
    cloth = [(1.122,-.008,.171,.197),(1.16,-.006,.149,.181),(1.231,-.003,.126,.162),
             (1.298,0,.119,.154),(1.361,-.002,.122,.158),(1.444,.003,.133,.167),
             (1.53,.01,.143,.179),(1.602,.008,.138,.193),(1.657,.002,.118,.226),
             (1.701,0,.101,.233),(1.729,0,.091,.182),(1.756,-.007,.079,.084),
             (1.786,-.01,.067,.067)]
    col = (WHITE,NIGHT,'353c5a')[i]
    def pigment(t,u):
        q = u*tau*47/48
        return a.tint(col,(FOG,LACQUER,MID)[i],.44*abs(sin(q))**4+.21*(cos(q)<0)+.32*exp(-((t-.4)/.064)**2))
    a.loft(pigment,cloth,n=48,outline=.71)
    def panel(y,q,r=.003):
        return a.on_loft(cloth,y,0,q,r)
    for s,_ in SIDES:
        def piping(t,u):
            y = 1.124+t*.484
            q = .785+.27*t-.14*sin(t*pi)+.074*u
            return panel(y,s*q)
        a.patch(piping,(NIGHT,IRIS,FOG)[i],26,3)
        if i == 0:
            # 肩带在高领下方交叠，绕过肩峰后收进侧缝。
            def strap(t,u):
                q = -.36+1.84*t + (u-.5)*.355
                return panel(1.739-.251*t+.036*(u-.5),q*s,.005+.004*(s>0))
            a.patch(strap,NIGHT,24,8,a.LEATHER)
            a.patch(lambda t,u:strap(.67+.095*t,u),MID,3,8,a.METAL)
            a.patch(lambda t,u:panel(1.53+.168*t,s*(1.134*(1-t)+.023*u)),FOG,12,2)
            a.patch(lambda t,u:panel(1.502+.19*t,s*(2.16+.89*t+.28*u)),NIGHT,18,6)
        else:
            a.patch(lambda t,u:panel(1.513+.19*t+.021*u,s*(.05+1.26*t+.32*u)),
                    (PEARL if i == 1 else LACQUER),18,8)
            if i == 1:
                for y in (1.31,1.393,1.476,1.559):
                    a.ball(PEARL,*panel(y,.46*s,.006),.008,.011,.011)
    for q in (0,pi):
        a.patch(lambda t,u:panel(1.123+.577*t,q+.054*(u-.5),.004),[MID,'647bc1',FOG][i],30,2)
    if i == 2:
        a.loft([MID,NIGHT,MID],[(1.069,-.006,.207,.217),(1.105,-.008,.187,.211),
                                (1.136,-.007,.17,.197)],n=40)
        return
    if not i:
        for s,_ in SIDES:
            a.curve(INK,[panel(1.693-.19*t,s*(.404-.404*t),.012) for t in (j/16 for j in range(17))],
                    [.0036]*17,a.LEATHER)
        a.ridge([INK,MID,INK],[(.169,1.442,0,.001),(.171,1.491,0,.023),(.166,1.519,0,.001)],(0,0,1),(.55,0,0))
        a.ball(ICE,.182,1.492,0,.006,.015,.009)
    else:
        a.loft([INK,WINE,PINK,WINE],[(1.154,-.006,.163,.193),(1.172,-.005,.154,.192),
               (1.2,-.005,.144,.183),(1.229,-.004,.134,.17)],n=40)
    # 以腰线处同一截面向外放量，侧缝提起，给抬腿和袖口留出空间。
    hem = [(.59,-.016,.372,.374),(.83,-.01,.25,.312),(.94,-.009,.231,.269),
           (1.042,-.007,.219,.237),(1.104,-.007,.197,.216),(1.126,-.008,.18,.205),
           (1.163,-.006,.151,.184)]
    for s,_ in SIDES:
        for front in (True,False):
            def petal(t,u,r=0):
                split = (.07 if not i else .19)*t*t
                q = split+(pi*.5-2*split)*u
                tip = (.921 if front else .866) if not i else (1.001 if front else .637)
                bottom = tip+abs(u-.31)*(.204 if not i else (.112 if front else .564))
                y = 1.163+(bottom-1.163)*t
                # 顺着两道前褶放出弧度，膝盖向外打开时不拉宽侧缝。
                if front:
                    ease = max(0,min(1,(1.122-y)/.175))
                    r += .05*ease*exp(-((q-.57)/.67)**2)
                return a.on_loft(hem,y,0,s*(q if front else pi-q),r)
            def dye(t,u):
                if u == 0 or abs(u-.5)<.018 or t == 1:
                    return NIGHT if not i else IRIS
                return a.tint(col, FOG if not i else LACQUER,.47*abs(sin(4*u))+.16*t)
            a.cut(petal,dye,rows=18,cols=32,depth=lambda t,u:petal(t,u,-.007),
                  lining=FOG if not i else WINE,reverse=front==(s>0),outline=.34)


def sleeve(a,i,s,side):
    name = 'BaseTop' if i == 2 else f'Suit{i}'
    def weight(x,y,z):
        if y>1.529:
            return a.blend(side+'UpperArm',side+'Shoulder',y-.49*(s*z-.235),1.578,1.742)
        return a.blend(side+'LowerArm',side+'UpperArm',y,1.259,1.421)
    a.bind(name,weight)
    z = s*.244
    inner = [(1.066,0,.041,.039),(1.145,.002,.045,.042),(1.243,0,.057,.051),
             (1.33,-.006,.059,.054),(1.408,-.002,.061,.056),(1.501,0,.061,.059),
             (1.602,0,.065,.064),(1.677,0,.076,.075),(1.713,0,.063,.061),(1.738,0,.031,.028)]
    a.loft([NIGHT,MID,MID,MID,NIGHT,MID,(PEARL,NIGHT,LACQUER)[i],(WHITE,NIGHT,IRIS)[i],
           (WHITE,LACQUER,LACQUER)[i],(PEARL,MID,MID)[i]],inner,z,28,outline=.53)
    if i == 0:
        # 持枪侧提起后缘。袖筒外褶微随上臂拖曳，滚边、袢带和衬里共用同一套权重。
        def cloth_weight(x,y,z):
            if y>=1.259:
                return weight(x,y,z)
            drag = .044*max(0,min(1,(1.259-y)/.16))*max(0,min(1,(s*z-.218)/.137))
            return {side+'LowerArm':1-drag,side+'UpperArm':drag}
        a.bind(name,cloth_weight)
        rows = [(1.038,-.031,.129,.105,PEARL),(1.048,-.031,.132,.108,WHITE),
                (1.064,-.031,.129,.105,WHITE),(1.071,-.032,.126,.104,FOG),
                (1.091,-.031,.132,.108,WHITE),(1.096,-.031,.139,.113,INK),
                (1.111,-.03,.138,.112,NIGHT),(1.117,-.03,.137,.112,LACQUER),
                (1.124,-.029,.136,.111,IRIS),(1.131,-.028,.135,.11,LACQUER),
                (1.139,-.027,.133,.108,INK),(1.192,-.021,.119,.099,MID),
                (1.284,-.021,.089,.078,NIGHT),(1.32,-.011,.092,.084,MID),
                (1.347,-.008,.079,.079,NIGHT),(1.386,-.005,.091,.084,'30445a'),
                (1.449,0,.088,.081,MID),(1.55,0,.091,.085,NIGHT),
                (1.562,0,.095,.088,LACQUER),(1.571,0,.094,.087,NIGHT),
                (1.579,0,.096,.088,IRIS),(1.588,0,.093,.086,NIGHT),(1.592,0,.068,.061,INK)]
        def bell(row,q):
            y,x,rx,rz,_ = row
            flare = max(0,(1.324-y)/.286)
            outward = s*sin(q)
            ridge = cos(6*q+3*y)
            ripple = (.007*ridge+.003*sin(3*q))*(flare+.19)
            x += .014*flare*flare*(1-cos(q))
            if s>0:
                # 枪尾上挑时经过前臂后方，只削去这一侧弧面，不收窄外侧喇叭口。
                x += .053*flare*max(0,-cos(q))**2
            lift = .109+.007*cos(q) if s>0 else .05+.064*cos(q)
            y += flare*(lift+.009*ridge)-.023*outward
            x += (rx+ripple)*cos(q)
            if s > 0:
                # 枪尾沿右腕背侧扫过。只把这一道外褶向前折回；衬里、滚边和袢带共用折线。
                angle = atan2(sin(q-2.40), cos(q-2.40))
                x += .047*flare*exp(-(angle/.57)**2)
            return x, y, z+(rz+ripple)*sin(q)+s*.039*flare
        inner_edge = [(1.175,-.019,.091,.073,INK),(1.114,-.028,.103,.086,LACQUER),
                      (1.063,-.03,.114,.092,FOG),(1.04,-.031,.12,.097,WHITE),rows[0]]
        a.surface([[bell(row,tau*k/48) for k in range(48)] for row in inner_edge],
                  [v[-1] for v in inner_edge],True,outline=.25,caps=False)
        a.surface([[bell(row,tau*k/48) for k in range(48)] for row in rows],
                  [v[-1] for v in rows],True,outline=.6,caps=False)
        for angle in (.12,1.17,2.21,3.26,4.31,5.35):
            def loop(t,u):
                q = s*(angle+.26*(u-.5)+.06*t)
                x,y,b = bell(rows[round(3+8*t)],q)
                height = .003+.004*sin(pi*u)
                return x+height*cos(q),y,b+height*sin(q)
            a.patch(loop,lambda t,u:a.tint(LACQUER,IRIS,1-abs(2*u-1)),8,6,a.LEATHER)
            a.ball(ICE,*loop(.5,.5),.005,.005,.005)
    if i == 1:
        # 腕侧硬衬偏向手背，内缘仍包住贴身护袖。
        a.loft([MID,LACQUER,WHITE,PEARL,FOG,INK],[(1.075,0,.058,.052),(1.105,0,.062,.062),
               (1.111,0,.067,.066),(1.245,-.004,.077,.069),(1.289,-.005,.075,.07),(1.304,0,.057,.051)],
               z+(.008 if s>0 else 0),24)
        for k in (0,1):
            a.ridge([MID,PEARL,WHITE],[(0,1.535,s*.292,.042),(0,1.641+.043*k,s*(.338-.022*k),.116),
                       (-.039,1.725+.062*k,s*(.382-.044*k),.003)],(1,0,0),(0,0,s*.194))
        a.ball(WINE,0,1.613,s*.351,.042,.046,.019)
        a.ball(PINK,0,1.613,s*.366,.023,.029,.008)


def trousers(a, i):
    name = 'BaseLegs' if i == 2 else f'Pants{i}'
    for s,side in SIDES:
        z = .105*s
        def weight(x,y,z):
            if y > .88:
                return a.blend(side+'UpperLeg','Hips',y,.973,1.155)
            return a.blend(side+'LowerLeg',side+'UpperLeg',y,.538,.685)
        a.bind(name,weight)
        fit = [(.137,-.005,.041,.037),(.269,-.01,.043,.04),(.357,-.016,.054,.046),
               (.45,-.019,.061,.052),(.491,-.017,.062,.051),(.554,-.007,.053,.047),
               (.588,.001,.054,.048),(.616,.005,.061,.053),(.647,.004,.06,.054),
               (.706,0,.07,.058),(.783,-.003,.082,.068),(.865,-.006,.092,.079),
                (.95,-.006,.106,.09),(1.028,-.006,.115,.098),(1.091,-.009,.091,.066)]
        def leg_color(t,u):
            c = ('62607e','242441','394263')[i]
            return a.tint(c,INK,.43-.31*cos(tau*u-.44*s)+.17*sin(t*19))
        a.loft(leg_color,fit,z,32,outline=.66)
        a.patch(lambda t,u:a.on_loft(fit,.236+.703*t,z,s*(1.502+.123*u+.134*cos(7*t)),.0018),
                (MID,LACQUER,IRIS)[i],32,3)
        # 实体运动裤脚与裤腰相交接，里层为整条不透明长裤。
        if i != 2:
            bottom = .871 if not i else .693
            leg = [(bottom,0,.105,.09),(bottom+.011,0,.109,.093),(bottom+.027,0,.108,.091),
                   (.932,-.005,.112,.094),(.998,-.007,.123,.101),(1.068,-.009,.114,.089),(1.11,-.009,.059,.046)]
            a.loft([INK,('323245',PINK)[i],INK,NIGHT,'232635',INK,INK],leg,z,32,outline=.62)
            a.patch(lambda t,u:a.on_loft(leg,bottom+.018+(.982-bottom)*t,z,s*(1.109+.47*u+.23*t),.003),
                    (MID,LACQUER)[i],16,6)
            if i:
                a.loft([MID,PEARL,WHITE,FOG,MID],[(.511,-.01,.063,.058),(.575,.004,.069,.061),
                       (.634,.011,.071,.068),(.671,.008,.066,.06),(.689,0,.061,.057)],z,24)
                a.ridge([LACQUER,IRIS,ICE],[(.063,.548,z,.001),(.087,.628,z,.044),(.065,.686,z,.001)],
                        (0,0,1),(.24,0,0))
    a.bind(name,'Hips')
    a.loft([INK,INK,NIGHT,MID,NIGHT,INK],[(.968,-.009,.051,.095),(.995,-.008,.097,.155),
           (1.038,-.007,.133,.193),(1.077,-.007,.13,.187),(1.118,-.006,.123,.17),(1.157,-.005,.111,.139)],n=48)


def footwear(a,i,s,side):
    z = s*.105
    name = f'Boots{i}'
    mesh = a.meshes[name]
    start = len(mesh.vertices)
    a.boots(i,s,side)
    # 鞋底三个接触环保持原坐标与权重。脚面改成瓷白拼色或深色绑带。
    for j in range(start,len(mesh.vertices)):
        x,_,y = mesh.vertices[j]
        if y > .043:
            if not i:
                mesh.colors[j] = a.tint(mesh.colors[j], WHITE if x>0 else FOG, .93 if y<.166+.25*x else .054)
            elif y < .18:
                mesh.colors[j] = a.tint(mesh.colors[j],NIGHT,.44)
    a.bind(name,side+'LowerLeg',a.LEATHER)
    if not i:
        cuff = [(.159,0,.078,.068),(.174,0,.084,.071),(.205,-.008,.077,.066),
                (.263,-.008,.069,.064),(.307,-.011,.079,.069),(.334,-.01,.082,.071),(.342,-.01,.059,.053)]
        a.loft([INK,NIGHT,INK,'17182a',MID,INK,INK],cuff,z,24)
        a.ridge([INK,MID,INK], [(-.046,.237,z,.026),(-.078,.327,z,.057),(-.102,.449,z,.001)],
                (0,0,1),(-.42,0,0))
        a.ball(LACQUER,-.011,.287,z+s*.063,.025,.035,.009)
        a.ball(IRIS,-.011,.287,z+s*.073,.009,.023,.006)
    else:
        cuff = [(.181,-.007,.081,.078),(.217,-.009,.083,.076),(.248,-.011,.071,.067),
                (.371,-.016,.069,.064),(.471,-.014,.078,.067),(.502,-.013,.079,.07),(.508,-.012,.063,.059)]
        a.loft([INK,PINK,WINE,NIGHT,LACQUER,IRIS,INK],cuff,z,24)
        a.ridge([MID,PEARL,WHITE,PEARL],[(.054,.249,z,.002),(.056,.369,z,.046),
                 (.064,.478,z,.057),(.057,.527,z,.001)],(0,0,1),(.35,0,0))


def lance(a,i):
    # 枪轴穿过握点，所有截面均在 Grip 局部的垂直平面内。
    name = f'Blade{i}'
    def p(x,y=0,z=0):
        return x,.975+y,.244+z
    def section(keys,dye,n=12):
        a.surface([[p(x,ry*cos(tau*j/n),-rz*sin(tau*j/n)) for j in range(n)]
                   for x,ry,rz in keys],dye,True,outline=.48)
    a.bind(name,'Grip',a.LEATHER)
    section([(-1.056,.013,.013),(-1.036,.027,.027),(-.986,.031,.031),(-.969,.025,.025),
             (-.098,.024,.024),(.088,.024,.024),(.719,.028,.028),(.912,.03,.03)],
            [INK,MID,NIGHT,INK,NIGHT,NIGHT,MID,INK] if not i else [PINK,WHITE,FOG,WHITE,NIGHT,NIGHT,FOG,MID])
    a.bind(name,'Grip',a.METAL)
    for x in (-1.016,-.982,-.121,.105,.696,.729):
        section([(x,.028,.028),(x+.005,.033,.033),(x+.022,.033,.033),(x+.026,.028,.028)],
                [INK,MID if not i else WINE,LACQUER if not i else PINK,INK])
    if not i:
        section([(.717,.029,.029),(.771,.054,.041),(.852,.048,.041),(.905,.073,.044),
                 (.946,.107,.046),(1.022,.069,.042),(1.178,.041,.031),(1.382,.025,.021),(1.414,.004,.004)],
                [INK,NIGHT,INK,MID,'34415f',NIGHT,MID,INK,IRIS],8)
        for s in (-1,1):
            a.ridge([INK,MID,NIGHT,INK],[(*p(.745,.034*s),.002),(*p(.926,.076*s),.034),
                     (*p(.974,.076*s),.023),(*p(1.129,.043*s),.001)],(0,1,0),(0,0,1))
            a.bind(name,'Grip',a.CRYSTAL)
            for left,right in ((.75,.815),(.883,1.406)):
                path = [p(x,0,s*(.045 if x<.95 else .045-.05*(x-.95))) for x in (left,(left+right)/2,right)]
                a.curve('295edb',path,[.012,.014,.007],a.CRYSTAL)
                a.curve('8bcaff',[(x,y,z+.01*s) for x,y,z in path],[.004,.006,.003],a.CRYSTAL)
            a.bind(name,'Grip',a.METAL)
    else:
        section([(.72,.033,.033),(.848,.067,.058),(.941,.048,.043),
                 (1.118,.077,.047),(1.491,.001,.001)],[INK,PEARL,IRIS,WHITE,ICE],6)
        for s in (-1,1):
            a.ridge([FOG,WHITE,PEARL,IRIS],[(*p(.737,.025*s),.01),(*p(.865,.143*s),.055),
                     (*p(1.037,.156*s),.031),(*p(1.213,.081*s),.001)],(0,1,0),(0,0,.86))
            a.ridge([WINE,PINK,WHITE],[(*p(.869,.121*s),.023),(*p(.788,.164*s),.029),
                     (*p(.614,.211*s),.001)],(0,1,0),(0,0,.8))
            a.ball(WINE,*p(.886,0,s*.043),.073,.071,.026)
            a.ball(ICE,*p(.886,0,s*.067),.041,.046,.014)
