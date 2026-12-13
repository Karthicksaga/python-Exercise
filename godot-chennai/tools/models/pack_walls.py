#!/usr/bin/env python3
# Run from godot-chennai/: python3 tools/models/pack_walls.py src/game_engine/city/pack_walls.gd
import json,struct,glob,os,sys
import numpy as np
CT={5120:('i1',1),5121:('u1',1),5122:('i2',2),5123:('u2',2),5125:('u4',4),5126:('f4',4)}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
def load(p):
    d=open(p,'rb').read(); off=12; js=None; bn=b''
    while off<len(d):
        l,t=struct.unpack_from('<II',d,off); c=d[off+8:off+8+l]; off+=8+l
        if t==0x4E4F534A: js=json.loads(c)
        elif t==0x004E4942: bn=c
    def acc(i):
        a=js['accessors'][i]; bv=js['bufferViews'][a['bufferView']]
        dt,sz=CT[a['componentType']]; n=NC[a['type']]
        st=bv.get('byteStride',sz*n); o=bv.get('byteOffset',0)+a.get('byteOffset',0)
        if st==sz*n: return np.frombuffer(bn,dt,a['count']*n,o).reshape(-1,n)
        return np.stack([np.frombuffer(bn,dt,n,o+k*st) for k in range(a['count'])])
    out={}
    for nd in js['nodes']:
        if 'mesh' not in nd: continue
        V=[];I=[];b=0
        for pr in js['meshes'][nd['mesh']]['primitives']:
            v=acc(pr['attributes']['POSITION']).astype(float)
            i=acc(pr['indices']).reshape(-1).astype(int) if 'indices' in pr else np.arange(len(v))
            V.append(v);I.append(i+b);b+=len(v)
        out[nd['name']]=(np.concatenate(V),np.concatenate(I).reshape(-1,3),nd)
    return out
def clip(tri,lo,hi):
    # clip triangle to y band -> polygon
    pts=[tuple(p) for p in tri]
    for s,lim in ((1,lo),(-1,hi)):
        o=[]
        for k in range(len(pts)):
            a=pts[k];b=pts[(k+1)%len(pts)]
            da=s*(a[1]-lim);db=s*(b[1]-lim)
            if da>=0:o.append(a)
            if (da>=0)!=(db>=0):
                t=da/(da-db);o.append(tuple(a[j]+(b[j]-a[j])*t for j in range(3)))
        pts=o
        if len(pts)<2: return []
    return pts
def hull(P):
    P=sorted(set(map(tuple,np.round(P,2))))
    def half(Q):
        h=[]
        for q in Q:
            while len(h)>1 and (h[-1][0]-h[-2][0])*(q[1]-h[-2][1])-(h[-1][1]-h[-2][1])*(q[0]-h[-2][0])<=0: h.pop()
            h.append(q)
        return h[:-1]
    return half(P)+half(P[::-1])
def area(h): return abs(sum(h[i][0]*h[(i+1)%len(h)][1]-h[(i+1)%len(h)][0]*h[i][1] for i in range(len(h))))/2
out=[]
for f in sorted(glob.glob('assets/buildings/pack_100/*.glb')):
    V,T,_=load(f)['LOD0'];pts=[]
    for t in T:
        tri=V[t]
        if tri[:,1].max()<.25 or tri[:,1].min()>1.8: continue
        pts+=[(q[0],q[2]) for q in clip(tri,.25,1.8)]
    P=np.array(pts);lo=P.min(0);hi=P.max(0);h=hull(P);box=(hi-lo).prod()
    if area(h)/box>=.93: h=[(lo[0],lo[1]),(hi[0],lo[1]),(hi[0],hi[1]),(lo[0],hi[1])]
    else:
        while len(h)>28:
            # drop the point that costs least
            i=min(range(len(h)),key=lambda k:abs((h[k][0]-h[k-1][0])*(h[(k+1)%len(h)][1]-h[k-1][1])-(h[k][1]-h[k-1][1])*(h[(k+1)%len(h)][0]-h[k-1][0])))
            h.pop(i)
    out.append((os.path.basename(f)[:-4],h))
with open(sys.argv[1],'w',newline='\n') as g:
    g.write('class_name PackWalls\nextends RefCounted\n## Where each pack building\'s walls stand (`BuildingPack`, G-1974): the outline of the drawn LOD0\n## faces 0.25-1.8 m up, in the model\'s own frame (x, z, metres). A box where that fills 93 % of it,\n## else the hull in at most 28 points. Written by `tools/models/pack_walls.py`; the colliders use it, so\n## that a wall is solid where it is drawn. `tests/unit/test_pack_walls.gd` holds it to the models.\n\nconst OUTLINES: Dictionary[String, PackedFloat32Array] = {\n')
    for n,h in out: g.write('\t"%s": [%s],\n'%(n,', '.join('%.2f'%c for p in h for c in p)))
    g.write('}\n\n\n## The asset\'s wall outline (x, z), empty when it is not listed.\nstatic func outline(asset: String) -> PackedVector2Array:\n\tvar out := PackedVector2Array()\n\tvar flat: PackedFloat32Array = OUTLINES.get(asset, PackedFloat32Array())\n\tfor i in range(0, flat.size() - 1, 2):\n\t\tout.append(Vector2(flat[i], flat[i + 1]))\n\treturn out\n')
