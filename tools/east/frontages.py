"""Photo-based frontage studies. Names of non-landmark shops are illustrative."""
import json

def build(s, mosque=False):
    for name,color in [('Sand','d8bb9d'),('Ivory','ede2ce'),('Clay','c78869'),('Cream','e7cda9'),
                       ('Lintel','efe5d6'),('Shade','433833'),('Teal','1c5960'),('Blue','315674'),
                       ('Rust','a6462d'),('Canvas','d2b17a'),('Grille','86847f')]:
        s.mat(name,color)
    s.mat('Glazing','253946',.22,.25)
    def block(name,x,z,width,floors,finish,face=1,college=False):
        root=s.group('Frontages/'+name,(x,0,z),(0,0 if face==1 else 180,0))
        height=4.3+floors*3.12
        n=round(width/4)
        step=width/n
        def box(part,xyz,size,mat,solid=False):
            return s.box(root+'/'+part,xyz,size,mat,collision=solid)
        box('MainWall',(0,height/2,-8),(width,height,16),finish,True)
        box('Cornice',(0,height,.12),(width+.2,.44,.68),'Lintel')
        box('Parapet',(0,height+.54,-.2),(width,.82,.36),finish)
        box('ShopLintel',(0,4.1,.24),(width,.35,.66),'Lintel')
        for i in range(n):
            u=step*(i+.5)-width/2
            key=f'Bay{i}/'
            box(key+'Store',(u,1.63,.05),(step-.28,2.94,.16),'Glazing')
            box(key+'Pier',(u-.5*step+.115,2,.22),(.23,4,.54),finish,True)
            box(key+'Frame',(u,1.63,.16),(.065,2.94,.08),'Grille')
            paint='Teal' if college else ['Blue','Teal','Rust','Shade'][i%4]
            box(key+'Fascia',(u,3.49,.19),(step-.16,.72,.29),paint)
            if not college and i%3!=1:
                s.box(root+'/'+key+'Awning',(u,2.99,.74),(step-.18,.11,1.39),paint,(12,0,0))
            if not college or i==n//2:
                text='كلية طب الأسنان' if college else ['صيدلية','مكتبة','مخبز','قهوة'][i%4]
                s.node(root+'/'+key+'Lettering','Label3D',dict(text=json.dumps(text,ensure_ascii=False),
                     font_size=72,pixel_size=.004,outline_size=0,language='"ar"',shaded='true',
                     visibility_range_end=72,double_sided='false'),(u,3.5,.35))
            for k in range(floors):
                y=4.3+k*3.12
                path=key+f'Floor{k}/'
                bay=college or (i%3!=1 and k<floors-1)
                w=step-.48 if bay else 1.56
                box(path+'Reveal',(u,y+1.47,.065),(w+.15,2.39,.14),'Shade')
                box(path+'Window',(u,y+1.45,.151),(w,2.16,.065),'Glazing')
                box(path+'Mullion',(u,y+1.45,.206),(.076,2.18,.065),'Lintel')
                if bay:
                    box(path+'Slab',(u,y+.06,.53),(step,.18,1.18),'Lintel')
                    box(path+'Balustrade',(u,y+.61,1.05),(step-.1,.88 if college else .62,.13),finish)
                    box(path+'Coping',(u,y+1.03,1.05),(step,.089,.18),'Lintel')
                    box(path+'Partition',(u-step/2+.09,y+1.6,.54),(.18,3.12,1.1),finish)
                else:
                    box(path+'Sill',(u,y+.32,.13),(w+.4,.13,.37),'Lintel')
                    if k%3==0:
                        box(path+'AirConditioner',(u+.87,y+.58,.41),(.83,.49,.5),'Grille')
                if i==0 or i==n-1:
                    for j in range(4):
                        side=-1 if i==0 else 1
                        box(path+'Return'+str(j),(side*(width/2+.025),y+1.52,-2-3.8*j),(.08,1.96,1.44),'Glazing')
    if mosque:
        block('WestShops',-224,18.1,24,4,'Cream',-1)
        block('LoopShops',-142,20.7,14,6,'Sand',-1)
        return
    block('ApproachSouth',14,21.4,22,5,'Ivory',-1)
    block('ChampollionSouth',221,16.75,24,5,'Cream',-1)
    block('DentalCollege',150,19.35,73,7,'Sand',-1,True)
    block('WestCorner',178,-13.3,24,9,'Ivory')
    block('ChamplainShops',153,-13.4,24,7,'Clay')
    block('NorthArcade',128,-13.5,24,8,'Cream')
    block('EastCorner',221,-14.4,26,8,'Ivory')
    block('EastApartments',244,-14.5,19,7,'Sand')
    for i in range(3):
        block('Approach'+str(i),54+22*i,-13.3,21,6+i,['Cream','Sand','Ivory'][i])
