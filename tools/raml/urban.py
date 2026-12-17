"""Editable architecture around the Raml station plaza, in precinct metres.

All façades here are built looking out along local +Z. Shop frames, shutters,
stone trims, glazing and balconies retain their own pivots in the saved scene.
"""
from math import atan2, degrees, hypot


ART = 'res://assets/models/world/raml/urban/'


def materials(s):
    s.mat('IvoryStucco', 'fffdf8', pbr='plaster', tile=3.2)
    s.mat('ChalkTrim', 'eee6d8', rough=.82)
    s.mat('Coping', 'd5c3a5', rough=.73)
    s.mat('Ashlar', 'fff9ee', pbr='limestone', tile=2.1)
    s.mat('DoorReveal', '302d28')
    s.mat('Shutter', '817e75', .47, .35)
    s.mat('Graphite', '373c3e', .47, .53)
    s.mat('Glass', '263f46', .22, .32)
    s.mat('TrimGold', 'b58e48', .42, .55)
    s.mat('Fluorescent', 'fff0ce', emission=1.15)
    s.mat('CanvasRed', 'af4335')
    s.mat('CanvasGreen', '2f615c')
    s.mat('CanvasBlue', '234e78')
    for i, tone in enumerate(('fffffc','ffe5c7','e0d2bc','eceddf','f0d1bb')):
        s.mat(f'Facade{i}', tone, pbr='plaster', tile=5.6)
    for motif, count in [('sign',7),('books',3),('window',4)]:
        for i in range(count):
            s.mat(motif+str(i), 'ffffff', .6 if motif=='window' else .8,
                  texture=ART+f'{motif}{i}.png')
    s.materials['Mosaic'] = s.sub('StandardMaterial3D', {
        'resource_name':'"Glazed ceramic mosaic"',
        'albedo_texture':s.ext('Texture2D', ART+'harbour.jpg'),
        'normal_enabled':'true', 'normal_scale':.8,
        'normal_texture':s.ext('Texture2D', ART+'harbour_normal.png'),
        'roughness':.49, 'texture_filter':5})
    s.materials['Grille'] = s.sub('StandardMaterial3D', {
        'resource_name':'"Cast iron balcony grille"',
        'albedo_texture':s.ext('Texture2D', ART+'grille.png'),
        'metallic':.45, 'roughness':.53, 'transparency':2,
        'alpha_scissor_threshold':.42, 'cull_mode':2})


def bookstall(s, parent, x, y, z, width, height, style):
    rack = s.group(parent, (x,y,z))
    s.box(rack+'/Case', (0,height/2,0), (width,height,.26), 'DoorReveal')
    s.quad(rack+'/Paperbacks', (0,height/2,.131), (width-.04,height-.06),
           f'books{style%3}')
    s.box(rack+'/Counter', (0,height,.01), (width+.06,.052,.32), 'Shutter')


def shops(s, root):
    # Six 2.94 m shop bays behind a shaded arcade. The front edge of the
    # pediment is the measuring surface for the clear span of the plaza.
    for i, title in enumerate(('Books','Flowers','Mobile','Exchange','Press','Kiosk')):
        p = s.group(root+'/'+title, ((i-2.5)*2.94,0,-1.2))
        s.box(p+'/Recess', (0,1.7,.03), (2.91,3,.06), 'DoorReveal')
        s.box(p+'/Lintel', (0,2.955,.122), (2.79,.48,.13), 'Graphite')
        s.quad(p+'/ArabicFascia', (0,2.955,.189), (2.77,.46), f'sign{i+1}')
        s.cyl(p+'/Light', (0,3.19,.5), .025, 1.65, 'Fluorescent', (0,0,90))
        if i == 3:
            s.box(p+'/Rolldown', (0,1.46,.081), (2.66,2.51,.04), 'Shutter')
            for j in range(26):
                s.box(p+f'/Rolldown/Rib{j:02}', (0,j*.095-1.18,.022),
                      (2.64,.019,.022), 'Graphite')
        else:
            for j,x in enumerate((-.66,.66)):
                s.box(p+f'/Glass{j}', (x,1.46,.074), (1.271,2.44,.027), 'Glass')
                s.box(p+f'/Handle{j}', (x*.22,1.28,.155), (.029,.49,.06), 'TrimGold')
            s.box(p+'/Mullion', (0,1.46,.11), (.05,2.5,.1), 'Shutter')
            if i in (0,1,4,5):
                bookstall(s,p+'/Shelf',-.77,.205,.34,1.08,2.31,i)
                bookstall(s,p+'/Cart',.76,.205,.91,1.04,1.18,i+1)
                if i in (0,5):
                    s.box(p+'/Shade',(0,2.81,.776),(2.76,.053,.82),
                          'CanvasRed' if i==0 else 'CanvasGreen', (13,0,0))
                    s.box(p+'/Valance',(0,2.65,1.17),(2.76,.155,.025),'CanvasBlue')
        if i == 2:
            s.node(p+'/ShopLight','OmniLight3D', {
                'light_color':'Color(1, 0.87, 0.63, 1)',
                'light_energy':.57,'omni_range':6.0,'distance_fade_enabled':'true',
                'distance_fade_begin':35, 'distance_fade_length':10}, (0,2.85,.65))
    for i in range(7):
        x = 2.94*(i-3)
        s.box(root+f'/Jamb{i}', (x,1.72,-1.075), (.18,3.04,.25), 'Ashlar')
        c = s.group(root+f'/Column{i}', (x,0,-.34))
        s.box(c+'/Plinth',(0,.335,0),(.41,.27,.41),'Ashlar')
        s.cyl(c+'/Base',(0,.513,0),.197,.096,'ChalkTrim',top=.153)
        s.cyl(c+'/Shaft',(0,1.8,0),.149,2.5,'IvoryStucco',top=.125)
        s.cyl(c+'/Collar',(0,3.086,0),.155,.098,'ChalkTrim',top=.202)
        s.box(c+'/Capital',(0,3.185,0),(.42,.115,.42),'ChalkTrim')
        s.node(c+'/Body', 'StaticBody3D', {'collision_layer':25,'collision_mask':0})
        shape = s.sub('CylinderShape3D', {'radius':.157,'height':3.04})
        s.node(c+'/Body/Shape','CollisionShape3D',{'shape':shape},(0,1.72,0))


def mosaic_building(s):
    # Local +Z faces the tram terminal, local -Z faces Safiya Zaghloul.
    b = s.group('MosaicBuilding',(-37.5,0,2.75),(0,90,0))
    s.box(b+'/Shell', (0,1.81,-4.05), (18.42,3.22,5.70), 'IvoryStucco',collision=True)
    s.box(b+'/Fascia', (0,3.48,-3.51), (18.46,.49,6.9), 'IvoryStucco')
    s.box(b+'/Roof', (0,3.753,-3.51), (18.48,.118,6.96), 'Coping')
    # Parapet top 4.8 m on both sides, outside the raised central tablet.
    for i,z in enumerate((-1.09,)):
        s.box(b+f'/Parapet{i}', (0,4.24,z), (18.36,.94,.203), 'IvoryStucco')
        s.box(b+f'/Cap{i}', (0,4.748,z), (18.46,.104,.303), 'ChalkTrim')
    for i,x in enumerate((-9.08,9.08)):
        s.box(b+f'/Return{i}',(x,4.24,-4.05),(.21,.94,5.71),'IvoryStucco')
        s.box(b+f'/SideCap{i}',(x,4.748,-4.05),(.306,.104,5.71),'ChalkTrim')
        s.box(b+f'/EndPier{i}',(x,1.72,-.64),(.33,3.04,1.16),'Ashlar')
    rear = s.group(b+'/SafiyaMural',(0,0,-7.872),(0,180,0))
    for name, finish in [('StreetWall','IvoryStucco'),('Harbour','Mosaic'),('Trim','ChalkTrim'),
                         ('Sill','Ashlar'),('RoofRim','Coping'),('StreetParapet','IvoryStucco'),
                         ('ParapetCap','ChalkTrim')]:
        s.mesh(rear+'/'+name,(0,0,0),(0,0,0),s.ext('Mesh',ART+name+'.obj'),finish)
    wall = rear+'/StreetWall'
    s.node(wall+'/Body','StaticBody3D',{'collision_layer':17})
    for i in range(12):
        x = (i-5.5)*1.52
        z = .54*(1-(x/9.2)**2)
        s.node(wall+f'/Body/Section{i}','CollisionShape3D',
               {'shape':s.sub('BoxShape3D',{'size':'Vector3(1.54, 3.5, 1.6)'})},
               (x,1.95,z-.8),(0,degrees(atan2(1.08*x,9.2**2)),0))
    shops(s,b+'/Arcade')

    p = s.group(b+'/CentralPortico')
    s.box(p+'/Tablet',(0,5.04,-.90),(5.4,1.87,.37),'IvoryStucco')
    s.box(p+'/Crown',(0,5.985,-.90),(5.6,.123,.47),'ChalkTrim')
    s.quad(p+'/CentralExchange',(0,5.43,-.70),(4.55,.81),'sign0')
    for i,x in enumerate((-3.38,3.38)):
        s.box(p+f'/Step{i}',(x,4.64,-.97),(1.36,.95,.325),'IvoryStucco')
        s.box(p+f'/StepCap{i}',(x,5.145,-.97),(1.39,.1,.4),'ChalkTrim')
    s.mesh(p+'/Pediment',(0,4.099,-.4),(0,0,0),
           s.sub('PrismMesh',{'size':'Vector3(11.82, 1.09, 0.67)'}),'IvoryStucco')
    for i,sign in enumerate((-1,1)):
        s.box(p+f'/Rake{i}',(2.956*sign,4.12,-.384),
              (hypot(5.915,1.09),.135,.768),'ChalkTrim',(0,0,-sign*degrees(atan2(1.09,5.915))))
    s.box(p+'/Architrave',(0,3.59,-.407),(11.97,.17,.802),'ChalkTrim')
    for i in range(41):
        s.box(p+f'/Dentil{i:02}',((i-20)*.289,3.421,-.052),(.113,.161,.089),'ChalkTrim')


def balcony(s, root, y, width):
    p = s.group(root,(0,y,0))
    s.box(p+'/Slab',(0,0,.43),(width,.182,.92),'Coping')
    s.quad(p+'/Grille',(0,.535,.831),(width-.15,.917),'Grille')
    s.box(p+'/Rail',(0,1.02,.834),(width-.055,.046,.065),'Graphite')
    for i,side in enumerate((-1,1)):
        s.quad(p+f'/Return{i}',(side*(width/2-.075),.535,.415),(.83,.917),
               'Grille',(0,side*90,0))


def house(s, street, number, a, b, floors, tone, z, outward, left, right):
    width, height = b-a, 3.95+floors*3.23
    w = width/2
    root = s.group(f'{street}/House{number:02}',((a+b)/2,0,z),(0,outward,0))
    s.box(root+'/Stucco',(0,height/2,-5.5),(width-.025,height,11),
          f'Facade{tone}',collision=True)
    s.box(root+'/Cornice',(0,height-.17,-5.5),(width+.006,.21,11.5),'Ashlar')
    s.box(root+'/Roofline',(0,height+.255,-.105),(width-.054,.738,.241),'IvoryStucco')
    s.box(root+'/Coping',(0,height+.648,-.105),(width-.034,.064,.342),'Coping')
    s.box(root+'/RearParapet',(0,height+.22,-10.88),(width-.05,.54,.22),'IvoryStucco')
    offset = 1 if tone%2 else -1
    sx = w*.48*offset
    s.box(root+'/Stairwell',(sx,height+1.03,-6),(3.2,2.08,3.6),'Ashlar')
    s.box(root+'/StairRoof',(sx,height+2.1,-6),(3.46,.15,3.84),'Coping')
    s.box(root+'/StairDoor',(sx,height+.91,-4.18),(.94,1.82,.05),'Shutter')
    for index in range(1+tone%2):
        x = (w*.54-index*1.7)*-offset
        s.cyl(root+f'/Tank{index}',(x,height+.746,-7.5),.742,1.54,'Shutter')
        s.cyl(root+f'/TankLid{index}',(x,height+1.56,-7.5),.77,.1,'Graphite')
    s.box(root+'/Stringcourse',(0,3.695,.13),(width,.252,.35),'Ashlar')
    for i,sign in enumerate((-1,1)):
        s.box(root+f'/SideParapet{i}',((w-.135)*sign,height+.22,-5.5),(.22,.54,10.62),'IvoryStucco')
        s.box(root+f'/Pilaster{i}',((w-.288)*sign,(height+.2)/2,.071),
              (.462,height-.2,.216),'Ashlar')
        if (left, right)[i]:
            # The row ends open onto streets. Their windows turn the corner.
            wall=s.group(root+f'/Side{i}',(sign*w,0,-5.5),(0,sign*90,0))
            for f in range(floors+1):
                for j,x in enumerate((-3,0,3)):
                    s.quad(wall+f'/Shutter{f}_{j}',(x,2.19+f*3.23,.012),
                           (1.45,2.28),f'window{(j+f+tone)%4}')
    bays = max(4,round(width/3.43))
    pitch = (width-1)/bays
    for j in range(bays):
        x = (j-(bays-1)*.5)*pitch
        p = s.group(root+f'/Bay{j:02}',(x,0,.013))
        s.box(p+'/Unit',(0,1.545,.01),(pitch-.37,2.72,.175),'Glass' if j%3 else 'Shutter')
        s.quad(p+'/Sign',(0,3.17,.084),(pitch-.32,.53),f'sign{1+(j+tone)%6}')
        if j%3:
            s.box(p+'/Awning',(0,2.86,.473),(pitch-.19,.084,.95),
                  ['CanvasBlue','CanvasGreen','CanvasRed'][tone%3],(16,0,0))
            s.box(p+'/Doors',(0,1.53,.097),(.068,2.637,.075),'Graphite')
        for f in range(floors):
            y = 5.437 + f*3.23
            s.quad(p+f'/Shutters{f}',(0,y,.017),(1.49,2.42),f'window{(j*3+tone+f)%4}')
            s.quad(p+f'/RearShutters{f}',(0,y,-11.046),(1.4,2.23),
                   f'window{(j+tone+f)%4}',(0,180,0))
            s.box(p+f'/Hood{f}',(0,y+1.288,.107),(1.782,.153,.324),'IvoryStucco')
    for f in range(floors):
        if (f+tone)%3 != 1:
            balcony(s,root+f'/Balcony{f}',4.101+3.23*f,
                    pitch*(bays-2 if bays>=5 else 2))
        else:
            s.box(root+f'/Ledge{f}',(0,4.133+3.23*f,.051),(width-.168,.125,.266),'Coping')


def build(s):
    materials(s)
    mosaic_building(s)
    # In metres, leaving the side-street mouths open at both intersections.
    rows = [('EskandarWest',-27,0,[-43,-20,2,25],[3,5,4]),
            ('EskandarEast',-27,0,[32,49,67,84],[4,6,3]),
            ('SaadWest',28,180,[-42,-22,0],[4,3]),
            ('SaadEast',28,180,[9,30,47,66,84],[5,3,4,5])]
    for index,(name,z,yaw,limits,heights) in enumerate(rows):
        for n,floors in enumerate(heights):
            first,last = n==0,n==len(heights)-1
            if yaw:
                first,last=last,first
            house(s,name,n,limits[n],limits[n+1],floors,(index+n*2)%5,
                  z,yaw,first,last)
