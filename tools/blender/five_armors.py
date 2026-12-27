"""blender -b tools/blender/source/SK_Hero_Tripo.blend -P tools/blender/five_armors.py"""
import os,sys,bpy
from math import sin,cos,pi,tau
from mathutils import Vector
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import legendary_armors as lib
from relic_armors import c,limbs
sets={
'oni_rubro':'160e19 291323 b31329 f43a28 b66828 ffd88b ff3b18 fff2c5 430d23 830f27',
'lobo_boreal':'142135 313f5e 658baf e2faff 8799ad e8fbff 39ecff a6c9e0 15374b 265773',
'medico_cobre':'16121a 37211e 83502b d2aa5d b87836 ffe89a 90ff29 25753b 1b2223 313536',
'oraculo_violeta':'110d2a 23154c 6838b7 d691ff b78345 ffe198 ff6bff 412589 281248 50248b',
'colosso_magma':'130e16 251b27 492932 89413a a1451b f29327 ff4b04 ffd429 381b26 6d2824'}
sets={k:v.split() for k,v in sets.items()}
out=os.path.join(c.ROOT,'docs','art','cinco_lendarias')
os.makedirs(out,exist_ok=True)
sides=[(1,'l'),(-1,'r')]
def disk(a,x,y,z,r,b,k,edge=4,n=16):
    a.crest([(x+r*sin(i*tau/n),z+r*cos(i*tau/n)) for i in range(n)],y,(-1 if y>0 else 1)*r*.36,k,b,edge)
def gear(a,x,y,z,r,b):
    a.crest([(x+r*sin(i*pi/20)*(.81 if i%4<2 else 1),z+r*cos(i*pi/20)*(.81 if i%4<2 else 1)) for i in range(40)],y,r*.25,4,b,5)
    disk(a,x,y-r*.22,z,r*.62,b,0,5)
    disk(a,x,y-r*.43,z,r*.3,b,6)
def star(a,x,y,z,r,b):
    a.crest([(x+u*r,z+v*r) for u,v in [(0,1.34),(.24,.23),(.9,0),(.25,-.2),(0,-1.34),(-.25,-.2),(-.9,0),(-.24,.23)]],y,r*.37,5,b,4)
    a.gem(x,y-r*.38,z,r*.26,b,6,1.72)
def mane(a,x,y,z,w,b):
    for i in range(7):
        u=(i-3)/3
        a.spike([(x+u*w,y,z-22*u*u,40),(x+u*w*1.1,y-27,z-64-15*u*u,34),(x+u*w*1.32,y-45,z-132+19*(i%2)-18*cos(i),1)],b,3 if i%2 else 7)
def helmet(a,t):
    b='head'
    a.lathe([(1456,0,27,115,133),(1493,0,17,148,179),(1612,0,21,163,201),(1710,0,25,167,187),(1805,0,34,148,161),(1856,0,40,88,103),(1873,0,40,24,31)],[4,1,0,1,2,4],b,20)
    a.lathe([(1399,0,35,126,127),(1444,0,35,150,162),(1492,0,35,121,133)],[8,9],'neck')
    if t==0:
        a.lathe([(1683,0,24,223,219),(1700,0,24,231,228),(1721,0,24,206,219),(1790,0,24,175,191),(1864,0,27,115,135),(1894,0,30,40,56)],[4,1,2,1,4],b,24)
        a.crest([(-102,1598),(0,1636),(102,1598),(75,1493),(0,1465),(-75,1493)],-179,69,2,b)
        a.crest([(-77,1569),(0,1553),(77,1569),(44,1519),(0,1512),(-44,1519)],-234,13,0,b,1)
        for x in range(-2,3):a.spike([(x*21,-246,1551,9),(x*21,-251,1531,1)],b,7)
        for s,_ in sides:
            for j in range(4):
                z=1665-j*51
                a.crest([(s*117,z+23),(s*(186+j*9),z+40),(s*(210+j*10),z-38),(s*148,z-53)],-91,32,2 if j%2 else 1,b)
            a.spike([(s*58,-226,1526,17),(s*90,-248,1557,13),(s*98,-262,1601,1)],b,7)
            a.spike([(s*26,-194,1744,33),(s*131,-171,1775,36),(s*223,-143,1875,23),(s*246,-94,2016,2)],b,5)
            a.crest([(s*16,1659),(s*124,1699),(s*103,1653),(s*30,1635)],-188,18,6,b,2)
            a.crest([(s*13,1679),(s*141,1736),(s*116,1693),(s*26,1658)],-210,28,2,b,4)
        disk(a,0,-206,1751,54,b,1)
        a.gem(0,-226,1751,24,b)
    elif t==1:
        for s,_ in sides:
            a.crest([(s*48,1786),(s*198,1996),(s*178,1755),(s*125,1696)],-72,66,3,b)
            a.crest([(s*94,1783),(s*178,1942),(s*151,1770)],-131,19,1,b,7)
            mane(a,s*132,-82,1718,56,b)
            a.crest([(0,1735),(s*132,1811),(s*164,1707),(s*94,1662),(0,1686)],-154,63,3,b,7)
            a.crest([(s*23,1665),(s*137,1708),(s*93,1649),(s*38,1641)],-205,14,6,b,0)
            a.spike([(s*65,-226,1577,19),(s*62,-234,1483,1)],b,3)
        a.crest([(0,1826),(60,1737),(0,1634),(-60,1737)],-205,30,2,b)
        a.crest([(0,1711),(95,1582),(0,1548),(-95,1582)],-196,102,3,b,7)
        a.crest([(-45,1620),(45,1620),(0,1571)],-282,31,0,b,1)
    elif t==2:
        a.lathe([(1724,0,16,295,281),(1744,0,16,300,285),(1756,0,16,188,186),(1812,0,18,171,180),(1945,0,17,206,207),(1960,0,17,208,208)],[4,0,2,8,4],b,32)
        gear(a,0,-178,1814,66,b)
        for s,_ in sides:
            disk(a,s*80,-175,1650,71,b,1)
            a.ring(s*80,-206,1650,56,10,b,5)
            disk(a,s*80,-209,1650,42,b,6)
            gear(a,s*154,-104,1558,47,b)
        a.solid([[(r*cos(i*pi/6),y,z+r*sin(i*pi/6)) for i in range(12)] for y,z,r in [(-160,1587,84),(-252,1580,68),(-341,1538,41),(-391,1465,4)]],[2,4,1],b)
        for s,_ in sides:
            for i in range(3):disk(a,s*(49-i*7),-247-i*24,1590-i*8,8,b,0)
    elif t==3:
        a.lathe([(1700,0,9,318,289),(1716,0,9,335,304),(1744,0,10,237,222),(1778,0,11,196,199),(1827,0,10,173,175),(1927,-20,25,123,119),(2021,-71,39,88,78),(2059,-151,52,53,52),(2041,-231,69,25,24),(1997,-277,75,3,3)],[4,2,7,4,2,9,2,7,4],b,28)
        star(a,0,-204,1774,69,b)
        for s,_ in sides:
            a.crest([(s*24,1658),(s*108,1675),(s*67,1626),(s*34,1623)],-189,10,6,b,6)
            a.crest([(s*119,1702),(s*178,1696),(s*230,1464),(s*152,1382),(s*97,1554)],-129,37,9,b)
            a.rope([(s*267,-102,1714),(s*267,-100,1545)],b,5,3)
            star(a,s*267,-109,1540,34,b)
        a.crest([(0,1602),(83,1555),(0,1436),(-83,1555)],-182,21,1,b)
    else:
        for s,_ in sides:
            a.spike([(s*124,6,1737,62),(s*238,0,1809,56),(s*259,31,1911,30),(s*213,50,2014,2)],b,1)
            a.spike([(s*236,-3,1810,57),(s*246,7,1848,49)],b,6)
            a.crest([(s*5,1734),(s*102,1831),(s*186,1718),(s*114,1683),(s*9,1651)],-151,66,2,b)
            a.crest([(s*7,1650),(s*146,1696),(s*91,1619),(s*17,1628)],-181,25,6,b,6)
            a.crest([(s*32,1603),(s*158,1660),(s*135,1523),(s*50,1453)],-160,56,1,b)
        for x in range(-2,3):
            a.crest([(x*23-8,1599-abs(x)*14),(x*23+8,1599-abs(x)*14),(x*23+5,1470),(x*23-6,1470)],-193,12,6,b,4)
        a.crest([(0,1938),(56,1785),(0,1649),(-56,1785)],-170,59,1,b)
        a.gem(0,-222,1780,22,b,6,2)

def chest(a,t):
    b='chest'
    a.lathe([(977,0,14,184,161),(1078,0,12,180,166),(1254,0,28,220,196),(1352,0,35,229,203),(1424,0,51,124,133)],[8,1,2 if t!=3 else 9,4],c.nearest_weights,20)
    a.lathe([(940,0,10,202,173),(954,0,10,202,173),(1025,0,10,200,172),(1037,0,10,197,168)],[4,1,4],'hips')
    # Back plates, with a class emblem.
    a.crest([(0,1426),(170,1319),(122,1088),(0,1037),(-122,1088),(-170,1319)],193,-74,1,b)
    disk(a,0,256,1254,91,b,2)
    if t in (1,4):disk(a,0,292,1254,40,b,6)
    for s,sd in sides:
        arm='upperarm.'+sd
        a.lathe([(1240,s*254,22,118,130),(1262,s*254,22,124,136),(1376,s*218,24,123,142),(1426,s*201,31,69,91)],[4,1,2],arm)
        if t==0:
            for j in range(5):
                z=1375-j*53
                a.crest([(s*166,z+25),(s*353,z+41),(s*(400+j*4),z-45),(s*206,z-52)],-107,36,2 if j%2==0 else 1,arm)
                for x in (232,334):a.gem(s*x,-143,z-14,7,arm,5,1)
            a.spike([(s*231,-11,1408,27),(s*359,-12,1436,18),(s*413,-10,1491,1)],arm,4)
        elif t==1:
            for j in range(3):
                mane(a,s*(177+30*j),-25-55*j,1461-33*j,147,arm if j!=2 else b)
            a.spike([(s*249,8,1372,50),(s*375,28,1544,2)],arm,7)
            a.crest([(s*105,1281),(s*183,1319),(s*237,1220),(s*170,1105)],-145,42,2,b)
            a.spike([(s*97,-197,1322,20),(s*105,-206,1237,12),(s*81,-218,1189,1)],b,3)
        elif t==2:
            gear(a,s*270,-117,1311,85,arm)
            for i in range(2):
                x=s*(222+i*85)
                a.lathe([(1196,x,143,46,45),(1429,x,143,46,45),(1448,x,143,53,51),(1535-i*77,x,143,37,39),(1552-i*77,x,143,39,40)],[2,4,6,5],arm)
            a.crest([(s*89,1435),(s*221,1411),(s*110,1224),(0,1138)],-164,40,8,b)
            for i in range(3):disk(a,s*75,-186,1081+i*72,10,b,5)
            for i in range(2):
                x=s*(107+i*57)
                a.lathe([(863,x,-146,22,22),(880,x,-146,27,26),(957,x,-146,25,24),(966,x,-146,15,15),(995,x,-146,14,14)],[4,6 if i else 7,4,2],'hips',10)
        elif t==3:
            for j in range(3):
                a.leaf(s*(131+j*35),-118,1302-j*47,s*209,178-j*18,62,arm,7 if j==1 else 2)
            star(a,s*265,-171,1346,45,arm)
            for j in range(2):
                a.rope([(s*224,-176,1346-j*24),(s*157,-212,1268-j*28),(s*86,-220,1252-j*38),(0,-224,1265-j*45)],b,5,4)
            a.crest([(s*86,1414),(s*187,1304),(s*76,1062),(0,1140)],-170,38,9,b)
        else:
            for j in range(3):
                x=205+j*68
                a.spike([(s*x,22,1311,78),(s*(x+53),12,1472-j*41,56),(s*(x+101),18,1612-j*59,2)],arm,2 if j!=1 else 1)
            for j in range(2):
                z=1320-j*104
                a.crest([(s*165,z+84),(s*338,z+115),(s*442,z+11),(s*365,z-83),(s*254,z-62)],-115,91,1 if j else 2,arm)
                a.rope([(s*253,-201,z+57),(s*302,-213,z+9),(s*285,-213,z-4),(s*317,-201,z-53)],arm,6,7)
            for j in range(3):
                z=1341-j*100
                a.crest([(s*13,z+42),(s*178,z+74),(s*212,z-4),(s*80,z-85),(s*12,z-47)],-151,56,2,b)
    if t==0:
        for j in range(5):
            z=1340-j*60
            a.crest([(-167,z+58),(0,z+10),(167,z+58),(140,z-19),(0,z-47),(-140,z-19)],-165,33,2 if j%2 else 1,b)
            for x in [-117,-94,94,117]:a.gem(x,-198,z,6,b,5,1)
        disk(a,0,-199,1300,60,b,0)
        for j in range(3):disk(a,26*sin(j*tau/3),-222,1300+26*cos(j*tau/3),15,b,6)
    if t==1:
        for s in (-1,1):a.rope([(s*136,-176,1303),(-s*128,-175,1038)],b,4,18)
        a.ring(0,-207,1181,72,10,b)
        star(a,0,-221,1181,60,b)
    if t==2:gear(a,0,-204,1202,75,b)
    if t==3:star(a,0,-231,1253,107,b)
    if t==4:
        a.ring(0,-220,1244,112,17,b)
        disk(a,0,-237,1244,91,b,6)
        disk(a,0,-271,1244,46,b,7)
    if t==2:gear(a,0,-172,988,47,'hips')
    else:a.gem(0,-176,990,46,'hips')

def skirts(a,t):
    if t in (2,3):
        for s,sd in sides:
            b='upperleg.'+sd
            end=413 if t==2 else 269
            for j in range(2):
                x=110+j*85
                a.crest([(s*(x-71),957),(s*(x+35),956),(s*(x+128),end+133),(s*(x+45),end),(s*(x-53),end+63)],-136+j*23,29,8 if not j else 9,b)
            if t==3:star(a,s*169,-168,511,55,b)
            else:
                for j in range(4):disk(a,s*99,-166,897-j*96,11,b,5)
            a.crest([(s*8,971),(s*214,953),(s*322,end+100),(s*57,end)],231,-61,8,b)
    if t==0:
        for s,sd in sides:
            for i in range(5):
                z=924-57*i
                a.crest([(s*8,z+33),(s*211,z+15),(s*(251+i*6),z-62),(s*12,z-40)],-172,24,2 if i%2 else 1,'upperleg.'+sd)
                for x in (52,177):disk(a,s*x,-198,z-12,7,'upperleg.'+sd,5)
    if t==1:
        for s,sd in sides:mane(a,s*133,-151,954,88,'upperleg.'+sd)
    if t==4:
        for s,sd in sides:
            for j in range(3):
                z=880-j*92
                a.crest([(s*45,z+60),(s*191,z+81),(s*249,z-11),(s*140,z-108),(s*54,z-22)],-136,51,2,'upperleg.'+sd)
                a.rope([(s*83,-187,z+27),(s*128,-192,z),(s*132,-192,z-42)],'upperleg.'+sd,6,5)

def reverse_details(a,t,slot):
    b='chest'
    if slot=='helm':
        b='head'
        if t==0:
            for j in range(4):
                z=1680-j*57
                a.crest([(-188,z+20),(188,z+20),(201,z-51),(0,z-86),(-201,z-51)],182,-38,2 if j%2 else 1,b)
        if t==1:
            for j in range(2):
                for s,_ in sides:
                    for i in range(5):
                        x=s*(i*29+9)
                        a.spike([(x,176,1773-j*110,38),(x*1.08,202,1711-j*110,32),(x*1.26,221,1616-j*110+19*(i%2),2)],b,3 if i%2 else 7)
        if t==2:
            for j in range(2):a.lathe([(1536+j*109,0,20,177,191),(1558+j*109,0,20,178,191)],[2],b)
            disk(a,0,216,1601,55,b,7)
        if t==3:
            a.crest([(0,1782),(167,1671),(188,1440),(0,1372),(-188,1440),(-167,1671)],180,-60,9,b)
            disk(a,0,244,1583,40,b,6)
        if t==4:
            for s,_ in sides:
                a.rope([(s*57,181,1781),(s*106,198,1674),(s*64,214,1631),(s*86,192,1542)],b,6,6)
                a.spike([(s*75,182,1740,37),(s*135,257,1839,2)],b,1)
    if slot=='top':
        if t==0:
            for j in range(3):
                q=j*tau/3
                disk(a,47*sin(q),307,1254+47*cos(q),23,b,6)
            for s,_ in sides:
                a.rope([(0,266,1125),(s*156,218,1260),(s*172,173,1394)],b,4,11)
        if t==1:
            for s,_ in sides:
                for j in range(9):
                    x=s*(j*33+16)
                    a.spike([(x,156,1420,44),(x,216,1357,42),(x*1.15,265,1182+53*(j%2),1)],b,7 if j%2 else 3)
                a.spike([(s*95,260,1294,26),(s*136,282,1174,18),(s*82,299,1066,2)],b,3)
        if t==2:
            for s,_ in sides:
                x=134*s
                a.lathe([(1017,x,246,63,62),(1050,x,246,70,71),(1092,x,246,68,70),(1304,x,246,69,71),(1362,x,246,61,65),(1388,x,246,32,34)],[2,4,7,4,2],b)
                a.rope([(x,244,1372),(x,242,1437),(s*204,208,1466),(s*231,155,1422)],b,4,14)
            disk(a,0,308,1254,53,b,6)
        if t==3:
            a.ring(0,312,1211,163,7,b,5)
            for j in range(8):
                q=j*pi/4
                a.spike([(58*cos(q),316,1211+58*sin(q),22),(205*cos(q),316,1211+205*sin(q),1)],b,5)
            disk(a,0,320,1211,64,b,6)
        if t==4:
            for s,_ in sides:
                for j in range(3):
                    z=1345-j*95
                    a.spike([(s*111,192,z,55),(s*221,342,z+65,2)],b,1)
                    a.rope([(s*24,292,z),(s*135,257,z-35),(s*199,180,z+15)],b,6,7)
        for s,sd in sides:
            arm='upperarm.'+sd
            if t in [0,4]:
                for j in range(3):
                    z=1363-j*78
                    a.crest([(s*152,z+47),(s*330,z+66),(s*387,z-40),(s*223,z-66)],107,-61,2 if j%2 else 1,arm)
        if t==1:
            a.crest([(-132,1260),(0,1294),(132,1260),(0,1030)],-156, 28,1,b)
            for s,_ in sides:
                a.spike([(s*50,-126,1419,29),(s*78,-162,1369,25),(s*54,-182,1271,1)],b,3)
    if slot=='bottom':
        for s,sd in sides:
            b='upperleg.'+sd
            if t==0:
                for j in range(5):
                    z=928-60*j
                    a.crest([(s*6,z+23),(s*204,z+27),(s*241,z-57),(s*9,z-44)],144,-44,1 if j%2 else 2,b)
            if t==1 or t==4:
                for j in range(3):
                    z=941-j*69
                    a.crest([(s*6,z),(s*186,z+19),(s*229,z-79),(s*123,z-142)],142,-48,2 if j%2 else 1,b)
            if t==3:
                a.crest([(s*59,890),(s*155,791),(s*193,434),(s*93,590)],251,-23,2,b)
                disk(a,119*s,273,675,25,b,6)

def make(a,t,slot):
    reverse_details(a,t,slot)
    if slot=='helm':return helmet(a,t)
    if slot=='top':return chest(a,t)
    limbs(a,[1,0,1,2,2][t],slot)
    if slot=='bottom':return skirts(a,t)
    for s,sd in sides:
        glove=slot=='gloves'
        b=('lowerarm.' if glove else 'lowerleg.')+sd
        x,z,y=(342,911,-90) if glove else (181,285,-47)
        if t==0:
            for j in range(3):
                h=z+67-57*j
                a.crest([(s*(x-68),h+26),(s*(x+75),h+36),(s*(x+66),h-30),(s*x,h-56),(s*(x-60),h-22)],y,22,2 if j!=1 else 1,b)
        if t==1:
            mane(a,s*x,y+43,z+113,69,b)
            if not glove:
                for j in range(3):a.spike([(s*(161+48*j),-123,73,27),(s*(161+48*j),-215,19,1)],'foot.'+sd,3)
        if t==2:gear(a,s*x,y,z,61,b)
        if t==3:star(a,s*x,y,z,59,b)
        if t==4:
            a.crest([(s*(x-89),z+89),(s*(x+82),z+133),(s*(x+92),z-56),(s*x,z-129),(s*(x-65),z-66)],y,53,1,b)
            a.rope([(s*(x-30),y-49,z+73),(s*(x+20),y-57,z+14),(s*(x-7),y-57,z-25),(s*(x+3),y-51,z-62)],b,6,6)

def gallery(sc,cam,groups):
    for i,group in enumerate(groups):
        for ob in group:
            ob.hide_render=False;ob.hide_set(False);ob.modifiers.clear();ob.parent=None
            ob.location=((i-2)*1.05,0,0)
    cam.location=(0,-7,1.06)
    sc.render.resolution_x=2100;sc.render.resolution_y=920
    cam.data.ortho_scale=5.33
    def photo(angle,tag):
        for group in groups:
            for ob in group:ob.rotation_euler.z=angle
        sc.render.filepath=os.path.join(out,tag+'.png')
        bpy.ops.render.render(write_still=True)
    photo(0,'frente')
    photo(pi,'costas')
    photo(.53,'perspectiva')
    # Gallery render with the same metal, textile and emissive materials as the exports.
    for ob in list(sc.objects):
        if ob.type=='LIGHT':ob.hide_render=True
    sc.render.engine='CYCLES'
    sc.cycles.samples=7
    sc.cycles.max_bounces=3
    sc.cycles.use_denoising=True
    sc.world.color=(.27,.32,.43)
    sc.view_settings.view_transform='AgX'
    sc.view_settings.look='AgX - Medium High Contrast'
    sc.view_settings.exposure=-.12
    def light(pos,power,size,color,target=(0,0,1)):
        lamp=bpy.data.lights.new('Softbox','AREA')
        lamp.energy=power;lamp.shape='DISK';lamp.size=size;lamp.color=color
        ob=bpy.data.objects.new('Softbox',lamp);c.COL.objects.link(ob)
        ob.location=pos
        ob.rotation_euler=(Vector(target)-ob.location).to_track_quat('-Z','Y').to_euler()
    light((-3,-3,4.2),380,3.3,(1,.83,.65))
    light((3,-2,2.3),220,2.6,(.56,.79,1))
    light((0,1.1,3.6),510,2.8,(.59,.78,1))
    light((0,-4,1.1),115,2,(1,.86,.77))
    # Curved cyclorama
    p=[(-4,-.002),(.65,-.002)]+[(.65+cos(q*pi/20),1+sin(q*pi/20)) for q in range(-9,1)]+[(1.65,5)]
    mesh=bpy.data.meshes.new('Fundo')
    mesh.from_pydata([(x,y,z) for y,z in p for x in (-8,8)],[],[(j,j+1,j+3,j+2) for j in range(0,len(p)*2-2,2)])
    wall=bpy.data.objects.new('Fundo',mesh);c.COL.objects.link(wall)
    m=bpy.data.materials.new('Ardósia');m.use_nodes=True
    shader=m.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Base Color'].default_value=(.009,.015,.032,1)
    shader.inputs['Roughness'].default_value=.88
    shader.inputs['Specular IOR Level'].default_value=.15
    wall.data.materials.append(m)
    for f in mesh.polygons:f.use_smooth=True
    cam.location=(0,-7,1.51)
    cam.rotation_euler=(Vector((0,0,1.075))-cam.location).to_track_quat('-Z','Y').to_euler()
    cam.data.ortho_scale=5.37
    sc.render.resolution_x=2400;sc.render.resolution_y=1050
    photo(.12,'colecao')



lib.forge(sets,make,gallery)


