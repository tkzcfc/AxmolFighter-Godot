"""LING • silver bob, academy dress and push blade. Coordinates in rig space."""
from functools import lru_cache
from math import cos, exp, pi, sin, tau, sqrt
from pathlib import Path
from runpy import run_path


SIDES = ((1, 'Right'), (-1, 'Left'))
INK, NAVY, STEEL, SNOW = '111024', '25253c', 'a2a6c8', 'fffdfb'
IRIS, PERIWINKLE, JADE = '584abe', 'c1c1ff', '38c29a'


def _unit(t):
    return min(1, max(0, t))


def _portrait(a, tools):
    # Rounded temples, a smaller jaw, short bridge and low, wide eye sockets.
    # Keep the features and their makeup in the same millimetre coordinates.
    world, spline, pen = (tools[k] for k in ('_world', '_curve', '_pen'))
    expression = tools['expression']
    a.bind('Face', 'Head')
    profile = [(4,4,108,103,91), (9,20,118,89,62), (18,38,123,69,22),
               (33,59,126,48,-24), (56,86,128,21,-83), (76,101,128,8,-109),
               (101,111,127,2,-127), (127,115,125,-1,-139), (154,117,128,-2,-146),
               (196,119,129,-6,-147), (243,113,116,-8,-139), (290,86,90,-9,-109),
               (316,54,57,-10,-75), (332,5,0,-10,-19)]

    @lru_cache(maxsize=512)
    def section(h):
        return spline(profile, h)

    def face(u, h):
        w, front, side, _ = section(h)
        def spot(x, y, rx, ry):
            return exp(-((abs(u)-x)/rx)**2-((h-y)/ry)**2)
        return (side+(front-side)*max(0, 1-(u/w)**2)**.39 + 10.6*spot(0,76,10,12)
                + 4.9*spot(0,92,13,31) - 5*spot(54,119,34,26) + 2*spot(71,89,25,15)
                + 2.2*spot(0,44,17,5) + 2*spot(0,35,16,5) - 2.1*spot(21,40,6,5))

    rows, colors = [], []
    for h in sorted({r[0] for r in profile} | set(range(8,173,4)) | set(range(182,327,12))):
        w, _, side, back = section(h)
        ring, palette = [], []
        for j in range(-40,72):
            angle = pi*j/80 if j < 40 else pi/2+pi*(j-40)/32
            u = -w*sin(angle)
            x = face(u,h) if j < 40 else side+(side-back)*cos(angle)
            y = h
            c = a.tint('fffce5','e6a8a2',max((83-x)/96,(h-131)/44,(17-h)/20))
            if j < 40:
                c = a.tint(c,'ff9d93',.48*exp(-((abs(u)-72)/33)**2-((h-88)/14)**2))
                c = a.tint(c,'bd747a',.43*exp(-((h-139)/11)**2-((abs(u)-50)/35)**2))
                c = a.tint(c,'ef8d76',.58*exp(-(u/10)**2-((h-70)/5)**2))
                c = a.tint(c,'ec8887',.53*exp(-(u/18)**2-((h-39)/6)**2))
                y += (1.5*exp(-(u/7)**2)+2*exp(-((abs(u)-20)/7)**2))*exp(-((h-40)/6)**2)
                if h == 40:
                    c = a.tint(c,'803b4c',_unit((24-abs(u))/7)*(.95-.36*exp(-(u/5)**2)))
            ring.append(world(u,y,x))
            palette.append(c)
        rows.append(ring)
        colors.append(palette)
    tools['_paint'](expression(a.surface, 'mouth'), rows, colors, True, .44)

    def skin(u,h,d):
        return world(u,h,face(u,h)+d)
    pen(a.surface, skin, [(-6,73,.1),(-2,70,1),(2,70,.25)],'bc766d',.42,10)
    pen(a.surface, skin, [(-5,78,.1),(-2,80,1.4),(1,80,.1)],'fffef4',.48,9)
    pen(a.surface, skin, [(-7,35,.1),(-3,35,.9),(2,35,.1)],'ffede0',.52,8)

    lids = [(19,120,119),(29,126,110),(43,134,102),(56,139,100),
            (71,142,103),(84,141,112),(91,138,126),(93,136,135)]
    for s,_ in SIDES:
        tools['_ear'](a.surface,s)
        def eye(u,h,d):
            bulge = _unit(1-((u-56)/38)**2-((h-120)/24)**2)
            return skin(u*s,h,d+3.7*bulge)

        # The rings, radial flecks, pupil and all three glints share one moving dome.
        iris = expression(a.surface, 'iris', lids, eye)

        def lens(x,y,w,h,depth,tones,n=30):
            rows = [[] for _ in tones]
            for i in range(n+1):
                theta = (i/n-.5)*3.12
                u = x+w*sin(theta)
                top, bottom = spline(lids,u)
                hi, lo = min(top,y+h*cos(theta)), max(bottom,y-h*cos(theta))
                for j,row in enumerate(rows):
                    row.append(eye(u,lo+(hi-lo)*j/(len(rows)-1),depth))
            iris(rows,tones)

        whites = [[] for _ in range(5)]
        for j in range(38):
            u = 19+j*2
            top, bottom = spline(lids,u)
            for row,f in zip(whites,(0,.35,.66,.7,1)):
                row.append(eye(u,bottom+(top-bottom)*f,.55))
        expression(a.surface, 'white', lids)(whites,['ffdcd4','fffdfc','fffef7','ddd9ed','827896'])
        lens(53,122,22,22,.95,['344675','0d1435','151331'])
        lens(53,122,19.2,20.3,1.3,['86bcff','549ffc','3556a5','1c2854','17152d'])
        for j in range(11):
            angle = (j-5)*.236
            iris([[eye(53+r*sin(angle)+dx*w,122-r*cos(angle),1.57) for dx in (-1,1)]
                  for r,w in [(11+j%3,.05),(16,.58+j%4*.27),(18,.08)]],
                 ['2259bf','c4f6ff','5aa8ff'])
        lens(53,123,9.5,13,1.68,['214e9e','091635','17142e'])
        lens(53-s*10,125,4.6,3.9,2,['b8e0ff','ffffff','ffffff'],14)
        lens(53-s*4.2,119,1.55,1.26,2,['91ceff','ffffff'],10)
        lens(53+s*8,109,3.5,1.9,2,['70ccff','e6ffff'],12)

        def stroke(region, points, color, lift=2.4):
            pen(expression(a.surface, region, lids, eye),eye,points,color,lift,24)
        stroke('upper', [(18,119,.15),(30,127,2),(48,137,3.4),(71,143,4.3),
                (85,142,5),(93,139,4.1),(100,144,.12)],['14122b','211b35','493250'])
        stroke('lower', [(77,106,.1),(87,115,1),(91,127,2.5),(93,140,3.5)],'22192f',1.58)
        stroke('upper', [(80,142,.01),(87,145,1.8),(94,152,.05)],'21162a')
        stroke('lower', [(87,128,.1),(92,133,2),(99,135,.12)],'1a132c')
        stroke('lower', [(45,101,.1),(57,100,.75),(73,104,.6),(82,110,.2)],'955d65',1.02)
        stroke('crease', [(24,131,.1),(49,145,.89),(76,151,.1)],'ae6e71',.81)
        stroke('brow', [(16,148,.15),(29,151,2.4),(58,161,3.2),(76,162,1.7),(94,155,.1)],'695873',.95)


def _bob(a, tools, alt):
    # A single undercut with overlapping porcelain locks. Angle zero is the
    # part above the bridge; positive angles run towards the two jade clips.
    a.bind(f'Hair{alt}', 'Head')
    spline, world = tools['_curve'], tools['_world']
    profile = [(-44,115,128,109),(0,136,147,130),(54,152,158,152),
               (114,159,163,172),(185,157,164,178),(230,146,156,171),
               (285,119,132,147),(322,82,97,106),(341,46,56,60),(350,3,4,4)]
    pearl = 'fffdfc' if not alt else 'e1ebff'
    low = 'bbb5c3' if not alt else '8885af'
    mid = 'ebe7ec' if not alt else 'c3cbee'

    @lru_cache(maxsize=1024)
    def radial(h):
        return spline(profile,h)

    def point(angle,h,d=0):
        w,front,back = radial(h)
        return world(-(w+d)*sin(angle),h,-8+(front+d if cos(angle)>0 else back+d)*cos(angle))

    def fall(angle):
        edge = abs(angle)
        return 14 + 12*cos(2*angle) - (44 if alt else 0) + 15*exp(-((edge-1.65)/.62)**2)

    def hairline(theta):
        brow = (193+41*cos(theta*2) if alt else 156+4*sin(3*theta))
        return fall(theta)+(brow-fall(theta))*_unit((.91-abs(theta))/.16)

    def base(t,u):
        angle = tau*(u*127/128-.5)
        h = hairline(angle)+(350-hairline(angle))*sin(t*pi/2)
        return point(angle,h,-min(9,(350-h)*.8))
    a.surface([[base(j/24,k/127) for k in range(128)] for j in range(25)],
              lambda t,u:a.tint('a49bb0' if alt else 'cdc6d2',mid,min(1,t*3.2)),True,caps=False,outline=.44)
    # Narrow seams on the root side, broad stepped highlights and a lavender
    # inner lip. Adjacent outer locks terminate at different angles and heights.
    def strand(angle, width, end, sweep, depth, fringe=False):
        def strand_pt(t,u):
            theta = angle+sweep*(1-t)+(.09 if fringe else .045)*sin(pi*t)
            taper = _unit(t*(10 if fringe else 6))**.62
            theta += (u-.5)*width*(.032+.968*taper)
            h = end+(349-end)*sin(t*pi/2)
            peak = sin(pi*u)**.68
            lift = depth*peak + 1.8*sin(7*pi*u)*sin(pi*u)**2 - 2.3
            lift *= _unit((350-h)/19)
            if fringe:
                lift += (9+7*sin(t*pi))*_unit((350-h)/45)
            return theta,h,lift
        def color(t,u):
            angle,h,d = strand_pt(t,u)
            shine = h+10*sin(5*angle)+4*cos(18*angle)+5*sin(34*angle)
            c = a.tint(low,mid,_unit((h-44)/172))
            c = a.tint(c,pearl,_unit((shine-173)/27)*_unit((344-h)/39))
            c = a.tint(c,pearl,(.74 if fringe else .38)*sin(pi*u))
            c = a.tint(c,'948899',.44*_unit((h-306)/43))
            c = a.tint(c,'96899d',.45*(1-sin(pi*u)**.4))
            return a.tint(c,'ffffff',.79*exp(-((shine-242)/9)**2))
        steps = 22 if fringe else 26
        grid = [[point(*strand_pt(i/steps,j/10)) for j in range(11)] for i in range(steps+1)]
        a.surface(grid,color,outline=.32)
        for k in (0,-1):
            a.surface([[row[k],point(theta,h,d-13)] for i,row in enumerate(grid)
                       for theta,h,d in [strand_pt(i/steps,0 if not k else 1)]],['a7a0b4']*(steps+1))
        for u in (.21,.78):
            path = []
            for j in range(15):
                theta,h,d = strand_pt(.04+j*.028,u+.036*sin(pi*j/14))
                path.append(point(theta,h,d+.32))
            a.curve('ffffff' if u<.5 else low,path,[.00014+.0007*sin(pi*j/14) for j in range(15)],a.PORTRAIT,5)

    for j in range(19):
        theta = .93+(tau-1.86)*j/18
        strand(theta,.346,fall(theta)-15-11*sin(13*theta),.109*cos(4*theta)-.11*sin(theta),13+3*cos(3*theta))
    for s,_ in SIDES:
        strand(.84*s,.265,(-39 if alt else -5)-8*s,-.11*s,18,True)
        strand(.756*s,.174,(-22 if alt else 11)+10*s,-.073*s,15,True)
    if alt:
        for i in range(7):
            strand(-.66+.22*i,.33,164+60*exp(-((i-4)/1.5)**2),-.39+.035*i,13,True)
    else:
        for i,(h,drift) in enumerate([(151,-.01),(145,.046),(147,-.025),(149,-.035),
                                      (155,-.04),(150,.012),(147,.054),(152,.052),(157,.07)]):
            strand(-.68+.17*i,.263,h,drift,13+2*sin(4*i),True)
    # Small sprung cowlick over the off-centre whorl.
    keys = [(0,2,335,4),(1,8,351,-6),(2,-3,366,-17),(3,-24,371,-20),(4,-37,362,-17)]
    a.curve(mid,[world(*spline(keys,j/5)) for j in range(21)],
            [.001+.007*(1-(j/20)**1.6) for j in range(21)],a.PORTRAIT,9)
    if not alt:
        for j in range(2):
            # Bridge the two raised temple locks, turning the tips back into the hair.
            rail = [point(1.03-(.36-.055*j)*t,248-(44-6*j)*t-25*j,
                          19+8*t+14*sin(pi*t)**.61) for t in (i/16 for i in range(17))]
            a.curve('10543f',rail,[.0052]*17,a.PORTRAIT,10)
            a.curve('56bd91',[a.V(p)+a.Y*.003+a.X*.002 for p in rail],[.0033]*17,a.PORTRAIT,8)
    else:
        # Double diamond barrette with a suspended stone.
        for j in range(2):
            x,y,z = point(-.99-.26*j,210-19*j,25)
            a.ridge(['44376f','a996ff','f4ebff'],[(x,y-.032,z,.001),(x,y,z,.023),(x,y+.032,z,.001)],
                    (.83,0,.53),(.5,0,-.77))
            a.ball(JADE,x+.008,y,z-.014,.01,.014,.01)


def _body(a):
    def neck(x,y,z):
        if y > 1.813:
            return a.blend('Neck','Head',y,1.819,1.89)
        return a.blend('Chest','Neck',y,1.731,1.811)
    a.bind('Body',neck,a.PORTRAIT)
    a.loft(['f6c5b3','fff3df','f7cfb9','efb5a4','cf8a81'],
           [(1.685,0,.085,.09),(1.745,-.008,.061,.06),(1.79,-.012,.052,.051),
            (1.833,-.015,.054,.055),(1.9,-.014,.065,.062)],n=32)
    for s,side in SIDES:
        a.forearm(s,side)
    # The wrist gasket is common to both uniform sleeves and the training kit.
    for s,side in SIDES:
        a.bind('Gloves',side+'LowerArm',a.METAL)
        a.loft([INK,STEEL,'fefaff',NAVY],[(1.057,0,.046,.044),(1.06,0,.048,.046),
               (1.064,0,.048,.046),(1.066,0,.047,.045)],s*.244,24,outline=0)


_COAT = [(1.10,-.004,.16,.226),(1.119,-.003,.16,.221),(1.21,-.003,.135,.194),
         (1.316,-.008,.114,.157),(1.365,-.006,.115,.153),(1.402,-.002,.12,.159),
         (1.495,.01,.137,.18),(1.55,.009,.143,.188),(1.61,.003,.138,.194),
         (1.675,-.003,.119,.231),(1.706,-.005,.105,.224),(1.73,-.006,.09,.186),
         (1.754,-.009,.072,.112),(1.763,-.011,.062,.065)]


def _breast(a,y,z,d=0):
    x,w,r = a.section_at(_COAT,y)
    return x+w*sqrt(max(.008,1-(z/r)**2))+d,y,z


def _trim(a, project, outline, paint, depth, rim=None, thickness=.003):
    # Curved applique, specified as (height, left edge, right edge) stations.
    rows = []
    for lo,hi in zip(outline,outline[1:]):
        for i in range(5):
            h, left, right = (x+(y-x)*i/5 for x,y in zip(lo,hi))
            rows.append([project(h,left+(right-left)*k/10,depth) for k in range(11)])
    h,left,right = outline[-1]
    rows.append([project(h,left+(right-left)*k/10,depth) for k in range(11)])
    a.surface(rows,paint)
    if rim:
        for edge in (0,-1):
            a.curve(rim,[row[edge] for row in rows],[thickness]*len(rows),n=7)


def _torso(a, alt):
    training = alt == 2
    key = 'BaseTop' if training else f'Suit{alt}'
    a.bind(key,a.torso)
    outer = ('35354e','f5f5ff','454c72')[alt]
    shadow = ('1b1a30','aaaecd','222843')[alt]
    def paint(t,u):
        angle = tau*u*47/48
        fold = .85-.55*abs(sin(3*angle))**10-.29*exp(-((t-.31)/.09)**2)
        return a.tint(shadow,outer,fold+.21*cos(2*angle))
    a.loft(paint,_COAT,n=48,outline=.57)
    def front(y,z,d):
        return _breast(a,y,z,d)
    for s,_ in SIDES:
        def panel(y,z,d):
            return front(y,s*z,d)
        def rear(y,z,d):
            x,_,_ = panel(y,z,d)
            return 2*a.section_at(_COAT,y)[0]-x,y,s*z
        for fn in (panel,rear):
            path = [fn(y,z,.001) for y,z in [(1.105,.15),(1.205,.122),(1.312,.092),
                    (1.365,.098),(1.40,.108),(1.495,.139),(1.55,.15),(1.61,.163),(1.669,.188)]]
            a.curve(shadow,path,[.0025]*len(path),n=6)
        if training:
            _trim(a,panel,[(1.11,.13,.145),(1.35,.081,.096),(1.56,.11,.136),
                            (1.684,.162,.194)],JADE,.005)
            continue
        _trim(a,panel,[(1.513,0,.001),(1.696,0,.092),(1.744,0,.059)],'eeedff',.004)
        lapel = [(1.476,.003,.004),(1.558,.038,.144),(1.604,.061,.099),
                 (1.62,.068,.146),(1.691,.088,.127),(1.748,.056,.071)]
        _trim(a,panel,lapel,lambda t,u:a.tint('161528','353552' if not alt else '53538b',u),.012)
        for edge in (-1,1):
            path = []
            for start,end in zip(lapel,lapel[1:]):
                for j in range(7):
                    y,z = (start[k]+(end[k]-start[k])*j/6 for k in (0,edge))
                    path.append(panel(y,z,.0145))
            a.curve(SNOW if edge==-1 else STEEL,path,[.0051 if edge==-1 else .002]*len(path),n=8)
        _trim(a,panel,[(1.614,.046,.047),(1.704,0,.09),(1.749,.047,.071)],
              lambda t,u:a.tint('b7b6d7',SNOW,.15+t+u),.016,STEEL,.0016)
        a.bind(key,a.torso,a.METAL)
        for y in (1.321,1.382,1.443):
            x,_,z = panel(y,.049,.006)
            a.ball(INK,x,y,z,.007,.013,.013)
            a.ball('e6e3ec' if not alt else 'd9af6d',x+.005,y,z,.007,.0103,.0103)
        a.bind(key,a.torso)
        # Rear yoke seam and two-button half belt follow the back.
        a.curve(STEEL if alt else '505070',[rear(1.593+.068*t,.178*t,.0028)
                for t in (j/15 for j in range(16))],[.0024]*16,n=6)
        _trim(a,rear,[(1.315,0,.1),(1.33,0,.113),(1.349,0,.105)],NAVY,.006)
        a.ball(STEEL,*rear(1.332,.087,.011),.006,.008,.008)
    if training:
        a.loft(NAVY,[(1.728,-.007,.09,.1),(1.779,-.01,.069,.068)],n=32)
        a.curve(STEEL,[front(y,0,.004) for y,*_ in _COAT],[.003]*len(_COAT),n=7)
    else:
        seam = [(1.1,.075),(1.215,.068),(1.405,.068),(1.493,-.01),(1.58,-.069)]
        edge = [front(y,z,.004) for lo,hi in zip(seam,seam[1:]) for i in range(9)
                for y,z in [tuple(x+(y-x)*i/8 for x,y in zip(lo,hi))]]
        a.curve(INK if not alt else '68698a',edge,[.002]*len(edge),n=6)
        a.loft(['9792b7','eeeefe',SNOW],[(1.722,-.008,.088,.098),(1.761,-.009,.077,.081),
               (1.78,-.011,.071,.073)],n=32,outline=.35)
        if alt:
            for y in (1.11,1.128):
                a.patch(lambda t,u:a.on_loft(_COAT,y+t*.008,0,tau*u,.003),NAVY,1,56)


def _tie(a,alt):
    a.bind(f'Collar{alt}',a.torso)
    def panel(h,z,d):
        return _breast(a,h,z,d)
    if not alt:
        _trim(a,panel,[(1.48,-.001,.001),(1.528,-.031,.031),(1.67,-.016,.016)],
              lambda t,u:a.tint('28265d','8579ff',1-abs(2*u-1)),.023,'232040',.002)
        for j in range(3):
            a.patch(lambda t,u:panel(1.515+.039*j+u*.024+t*.006,(u-.5)*(.045-.005*j),.025),
                    '9f9deb',2,8)
        _trim(a,panel,[(1.65,-.015,.015),(1.693,-.031,.031),(1.71,-.013,.013)],
              lambda t,u:a.tint('302974','9082ee',t*(1-abs(u-.5))),.026,'322751',.002)
    else:
        for s,_ in SIDES:
            def ribbon(h,z,d):
                return panel(h,s*z,d)
            _trim(a,ribbon,[(1.506,.053,.055),(1.54,.022,.064),(1.668,0,.025)],
                  lambda t,u:a.tint('105767','46c9b7',sin(u*pi)),.026,'14425e',.002)
            _trim(a,ribbon,[(1.601,.094,.099),(1.625,.012,.11),(1.662,0,.113),
                            (1.698,.069,.097)],lambda t,u:a.tint('09435c','49c7a5',sin(t*pi)*u+.15),
                  .042,'88ffe7',.002)
            a.curve('134469',[ribbon(1.65-.023*t,.015+.076*t,.044) for t in (j/9 for j in range(10))],
                    [.001+.004*sin(pi*j/9) for j in range(10)],n=7)
        a.ball('d3b581',*panel(1.648,0,.051),.017,.027,.027)
        a.ball('266f87',*panel(1.648,0,.063),.012,.021,.02)


def _sleeve(a,alt,s,side):
    key = 'BaseTop' if alt==2 else f'Suit{alt}'
    z = s*.244
    def weight(x,h,z):
        if h < 1.48:
            return a.blend(side+'LowerArm',side+'UpperArm',h,1.256,1.425)
        return a.blend(side+'UpperArm','Chest',h-.61*(abs(z)-.214),1.61,1.75)
    a.bind(key,weight)
    arm = [(1.075,0,.05,.048),(1.103,0,.052,.05),(1.118,0,.057,.054),
           (1.225,.003,.065,.059),(1.294,-.003,.069,.062),(1.318,-.003,.067,.061),
           (1.343,-.006,.073,.066),(1.36,-.006,.067,.061),(1.387,-.004,.07,.063),
           (1.49,0,.074,.068),(1.596,0,.081,.074),(1.648,0,.085,.075),
           (1.681,-.002,.075,.065),(1.706,-.002,.054,.047),(1.719,-.003,.019,.018)]
    dark = ('19192d','a4add0','222945')[alt]
    light = ('36364f','ffffff','4a5275')[alt]
    a.loft([a.tint(dark,light,t) for t in (.23,.28,.7,.65,.83,.31,.7,.27,.55,.65,.91,.74,.69,.8,.77)],
           arm,z,28,outline=.56)
    def wrap(h,theta,d=.002):
        return a.on_loft(arm,h,z,s*theta,d)
    for h,w,c in [(1.078,.024,SNOW if alt==0 else NAVY),(1.108,.006,STEEL),
                  (1.529,.014,SNOW if alt==0 else NAVY),(1.55,.008,STEEL if alt==0 else JADE)]:
        a.patch(lambda t,u:wrap(h+w*t,tau*u),c,2,32)
    if alt==2:
        for delta in (-.12,.12):
            a.patch(lambda t,u:wrap(1.123+.565*t,pi/2+delta+.118*u,.004),JADE,28,3)
        return
    # Shoulder boards with silver braid, and the shield on the sword arm.
    for j in (0,1):
        arc = [wrap(1.646+.018*j+.041*sin(pi*t),.41+2.32*t,.006) for t in (i/20 for i in range(21))]
        a.curve('deddf3' if not j else IRIS,arc,[.0045]*21,a.METAL,7)
    a.ball('d5b476',*wrap(1.673,pi/2,.009),.013,.012,.011)
    if s==1 or alt:
        def shield(y,u,d):
            return wrap(y,pi/2+u*14,d)
        _trim(a,shield,[(1.393,-.001,.001),(1.421,-.046,.046),(1.502,-.046,.046),
                        (1.514,-.001,.001)],NAVY,.005,'dcb874',.004)
        _trim(a,shield,[(1.419,-.001,.001),(1.461,-.028,.028),(1.493,-.001,.001)],
              IRIS if not alt else JADE,.007,SNOW,.0027)
        for sign in (1,-1):
            a.curve('efe6db',[shield(1.475-.015*j/7,.04*sign*(1-j/7),.012) for j in range(8)],
                    [.001+.004*j/7 for j in range(8)],a.METAL,6)


def _legs(a, alt):
    key = 'BaseLegs' if alt == 2 else f'Pants{alt}'
    if alt == 2:
        seat = [(1.016,-.007,.08,.145),(1.066,-.008,.115,.185),
                (1.115,-.009,.126,.188),(1.162,-.006,.119,.178),(1.215,-.007,.11,.157)]
    else:
        # Fit the lining inside the narrower waist of the pleated shell.
        seat = [(1.016,-.007,.08,.145),(1.066,-.008,.112,.181),
                (1.115,-.009,.113,.176),(1.162,-.006,.104,.165),(1.215,-.007,.1,.153)]
    a.bind(key,'Hips')
    a.loft('c2bfd1' if not alt else '1a1b34',seat,n=36,outline=.2)
    for s,side in SIDES:
        z = .105*s
        def weight(x,y,z):
            if y <= .68:
                return a.blend(side+'LowerLeg',side+'UpperLeg',y,.52,.68)
            if alt == 2:
                return a.blend(side+'UpperLeg','Hips',y,1.008,1.091)
            # Keep the stocking with the knee below the skirt. At the upper
            # thigh, draw it into the hip sooner under the leading folds.
            back = _unit((.025-x)/.12)
            outer = _unit((abs(z)-.111)/.053)*_unit((.065-x)/.061)
            tuck = _unit((y-.684)/.052)
            tuck = tuck*tuck*(3-2*tuck)
            return a.blend(side+'UpperLeg','Hips',y,
                           .669+.09*back+.095*outer-tuck*(.023-.006*back+.052*outer),
                           .956+.03*back+.02*outer-tuck*(.037-.019*back+.019*outer))
        a.bind(key,weight)
        leg = [(.103,-.007,.038,.037),(.15,-.01,.043,.042),(.208,-.012,.044,.041),
               (.295,-.014,.051,.044),(.395,-.019,.065,.056),(.461,-.015,.067,.059),
               (.526,-.007,.061,.054),(.568,.001,.06,.055),(.60,.004,.063,.059),
               (.644,0,.066,.06),(.695,-.003,.074,.064)]
        if alt == 2:
            leg += [(.769,-.006,.086,.075),(.867,-.007,.092,.08)]
        else:
            leg += [(.735,-.005,.082,.073),(.773,-.006,.088,.078),
                    (.82,-.007,.092,.08),(.867,-.007,.095,.082)]
        leg += [(.965,-.005,.093,.083),(1.051,-.005,.088,.076),(1.094,-.004,.078,.07)]
        def stocking(t,u):
            angle = tau*u*27/28
            light = .58+.34*cos(angle-s*.62)-.35*exp(-((t-.5)/.05)**2)
            light -= .65*_unit((t-.715)/.08)
            return a.tint(('b8b5c3','1d1a35','232844')[alt],('fffefa','554e74','495276')[alt],light)
        a.loft(stocking,leg,z,28,outline=.47)
        # Full-length opaque base, plus separate sewn-in shorts under the pleats.
        cuff = .919 if alt == 2 else .949
        shorts = [(cuff,-.007,.098,.087),(cuff+.01,-.007,.099,.088),(.98,-.005,.102,.09),
                  (1.043,-.007,.103,.087),(1.09,-.006,.104,.085),(1.112,-.006,.089,.081)]
        lining = (['13142b','35354b','24253c','202036','22213a','1b1d32'] if alt else
                  ['b7b4ca','dedde8','d2d1e0','c9c8dc','c2bfd1','b7b4ca'])
        a.loft(lining,shorts,z,24,outline=.18)
        if alt:
            for k in (0,1):
                if alt == 2:
                    a.patch(lambda t,u:a.on_loft(leg,.16+.74*t,z,s*(1.36+.25*k+.13*u),.003),
                            JADE if k else STEEL,28,3)
                else:
                    a.patch(lambda t,u:a.on_loft(leg,.716+.023*k+.011*t,z,u*tau,.002),
                            PERIWINKLE if k else JADE,2,32)


def _pleats(a,alt):
    def fade(lo, hi, value):
        u = _unit((value-lo)/(hi-lo))
        return u*u*(3-2*u)

    def weight(t, angle):
        # Firm under the jacket, yielding at mid-thigh, with free tips. A
        # narrow bridge at each centre line keeps the two halves connected.
        free = _unit((.77-t)/.77)
        q = free*(1.10-.10*free)*fade(0,.14,free)
        forward = cos(angle)
        right = fade(-.46, .46, sin(angle))
        if forward >= 0:
            drive = q*.45*fade(.08, .99, forward)
            pair = ('RightUpperLeg', 'LeftUpperLeg')
        else:
            drive = q*.34*fade(0, .97, -forward)
            pair = ('RightCoat', 'LeftCoat')
        return {k:v for k,v in [('Hips',1-drive),(pair[0],drive*right),
                                (pair[1],drive*(1-right))] if v > 0}

    count = 16 if not alt else 12
    pale,shade = (('fffefe','b0add2'),('565783','232542'))[alt]
    line = ('9795c4','9199de')[alt]
    lining = ('8d89a8', '373751')[alt]
    # The plaid and edge binding are part of the cloth, not lifted decals
    # that can part company with a fold under compression.
    def band(lo, hi, value, feather):
        return fade(lo-feather, lo, value)*(1-fade(hi, hi+feather, value))

    def color(t, u, k, fold):
        c = a.tint(shade,pale,.35+.63*fold-.64*fade(.63,.97,t))
        cross = max(.93*band(.226,.263,t,.008),.78*band(.297,.315,t,.007))
        grain = 0 if alt else max(.88*band(.35,.401,u,.02),.68*band(.463,.505,u,.017))
        c = a.tint(c,line,max(cross,grain))
        c = a.tint(c,shade,.77*band(.013,.038,t,.011))
        if alt and k % 3 == 0:
            stitch = abs((u-.5)/.133)+abs((t-.128)/.060)
            c = a.tint(c,JADE,.87*(1-fade(.58,1,stitch)))
        return c

    def point(t, angle, fold, inset):
        forward = cos(angle)
        front = max(0, forward)**2
        hem = (.883-.012*alt-.009*abs(sin(angle))-(.018-.007*alt)*front
               +.0027*sin(5*angle)+.0022*sin(3*angle)+.003*fold)
        y = hem+t*(1.165-hem)
        rib = .011*(1-.58*t)*fold - inset
        w = .245-.133*t+rib+(.077+.006*alt)*front*fade(0,.232,1.109-y)
        r = .284-.105*t+rib+.017*(1-t)**2*sin(angle)**2
        return -.008+w*forward,y,r*sin(angle)

    # One closed ring per station; the narrow turned hem gives the fabric a
    # finished underside without doubling the skirt above the hem. The shorts
    # remain the opaque inner layer when the skirt swings up.
    mesh = a.meshes[f'Pants{alt}']
    ts = (0,.013,.038,.053,.069,.099,.128,.157,.187,.218,.226,.263,.271,
          .290,.297,.315,.322,.41,.50,.59,.68,.77,.86,.94,1)
    us = (0,.05,.11,.18,.27,.33,.35,.401,.421,.446,.463,.5,.505,.522,
          .58,.64,.76,.84,.91,.96)
    def ring(t, inset=0, rise=0):
        row = []
        for k in range(count):
            for u in us:
                angle = tau*(k+u-.5)/count
                fold = fade(0,.22,u)*(1-fade(.76,1,u))
                x,y,z = point(max(0,t),angle,fold,inset)
                dye = color(t,u,k,fold) if t >= 0 else lining
                row.append(mesh.point((x,y+rise,z),weight(max(0,t),angle),dye,a.FABRIC,.32 if t >= 0 else 0))
        return row
    last = ring(-1,.004,-.0008)
    for t in ts:
        row = ring(t)
        mesh.stitch(last,row)
        last = row


def _shoe(a,alt,s,side):
    # Keep the baked contact rings, welt, and toe pivot. Re-last the upper
    # above the heel and extend the alternate into a split riding boot.
    key = f'Boots{alt}'
    mesh = a.meshes[key]
    start = len(mesh.vertices)
    a.boots(alt,s,side)
    for i in range(start,len(mesh.vertices)):
        x,negz,h = mesh.vertices[i]
        if not alt:
            h -= .105*_unit((h-.089)/.176)
            mesh.vertices[i] = x,negz,h
            if .004 < h < .022:
                mesh.colors[i] = SNOW
            elif h > .037:
                mesh.colors[i] = a.tint(mesh.colors[i],'272640',.49)
    if not alt:
        a.bind(key,lambda x,y,z:a.blend(side+'Foot',side+'LowerLeg',y-max(0,x)*.66,.085,.185),a.METAL)
        a.ball('dbc586',.041,.135,s*.144,.008,.008,.006)
        return
    z = s*.105
    a.bind(key,side+'LowerLeg',a.LEATHER)
    shaft = [(.169,-.012,.054,.048),(.205,-.01,.061,.058),(.231,-.014,.058,.054),
             (.304,-.014,.061,.055),(.41,-.019,.075,.067),(.46,-.015,.076,.068),
             (.485,-.013,.077,.071),(.51,-.011,.076,.07)]
    a.loft([INK,NAVY,'353251','363355','413e60','4f4b70',INK,'322b51'],shaft,z,28,outline=.52)
    for y,c in [(.472,PERIWINKLE),(.49,JADE)]:
        a.patch(lambda t,u:a.on_loft(shaft,y+.01*t,z,u*tau,.002),c,1,32)
    for sign in (-1,1):
        a.patch(lambda t,u:a.on_loft(shaft,.196+.27*t,z,sign*(.24+u*.09+.75*t),.0025),STEEL,18,3)


def _blade(a,alt):
    # The original single dart has a split silver housing over the knuckles.
    # Keep the broad faces on both sides: the grip rolls independently of the hand.
    a.bind(f'Blade{alt}','Grip',a.METAL)
    def p(x,y=0,z=0):
        return x,.975+y,.244+z
    a.tube('242039',p(-.105),p(.111),.021,18)
    for x in (-.1,-.073,.066,.094):
        a.tube(STEEL,p(x),p(x+.009),.027,14)
    steel = 'fdfcff' if not alt else '445171'
    gem = '7e68d4' if not alt else '37ebd0'
    def plate(points,d,middle,c,edge=NAVY):
        cx = sum(x for x,y in points)/len(points)
        cy = sum(y for x,y in points)/len(points)
        rows = [[p(cx+(x-cx)*scale,cy+(y-cy)*scale,middle+z) for x,y in points]
                for z,scale in [(-d,.9),(-d+.004,1),(d-.004,1),(d,.9)]]
        a.surface(rows,[c,edge,edge,c],True,outline=.22)
    for sign in (-1,1):
        outer = sign*.069
        plate([(-.153,.042),(-.081,.068),(.082,.064),(.142,0),(.075,-.055),
               (-.065,-.054),(-.103,-.011)],.012,outer,steel,STEEL)
        plate([(-.15,-.071),(-.097,-.056),(-.057,-.011),(.068,-.019),(.097,-.053),
               (-.089,-.085)],.01,outer,STEEL)
        plate([(-.135,.036),(-.078,.056),(.033,.05),(-.065,.038)],.005,outer+sign*.013,gem)
        for r,z,c in [(.039,.08,STEEL),(.031,.084,INK),(.021,.088,gem if alt else '353752')]:
            a.tube(c,p(.006,-.006,sign*z),p(.006,-.006,sign*(z+.007)),r,16)
    for x in (-.099,.097):
        a.tube(STEEL,p(x,0,-.07),p(x,0,.07),.019,12)
    tip = .509 if not alt else .65
    for s in ((0,) if not alt else (-1,1)):
        def point(t,y,z):
            return p(.084+t*(tip-.084),s*(.024+.034*sin(t*2.4))+y,z)
        for sign in (-1,1):
            for edge in (-1,1):
                rows = []
                for t,r in [(0,.037),(.12,.032),(.57,.021),(.86,.009),(1,.0005)]:
                    rows.append([point(t,edge*r*u,sign*r*v) for u,v in
                                 [(0,.46),(.22,.42),(.32,.43),(.76,.22),(1,0)]])
                a.surface(rows,lambda t,u:[gem,'534795' if not alt else '1f827c',steel,STEEL,SNOW][round(4*u)])


def build(api):
    tools = run_path(str(Path(__file__).with_name('portrait.py')))
    _portrait(api,tools)
    _body(api)
    for alt in range(3):
        _torso(api,alt)
        _legs(api,alt)
        for s,side in SIDES:
            _sleeve(api,alt,s,side)
    for alt in (0,1):
        _bob(api,tools,alt)
        _tie(api,alt)
        _pleats(api,alt)
        _blade(api,alt)
        for s,side in SIDES:
            _shoe(api,alt,s,side)
