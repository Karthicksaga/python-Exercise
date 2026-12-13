#!/usr/bin/env python3
"""The drawn walls, counters, columns and trunks of the place and landmark models that their own
`COL_` boxes leave out (a bus shelter's back wall was walked through, 11 Dec 2026): measures the
steep drawn faces 0.45-1.6 m above the ground that no box covers, joins them into boxes and writes
`data/places/extra_solids.json` (`ExtraSolids` reads it). Run from godot-chennai/ after a model changes.
With --check: prints what no box covers and exits 1 if a model has more than the file knows."""
import glob, json, os, struct, sys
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

def mat(nd):
    M=np.eye(4)
    if 'matrix' in nd: return np.array(nd['matrix']).reshape(4,4).T
    t=nd.get('translation',[0,0,0]);q=nd.get('rotation',[0,0,0,1]);s=nd.get('scale',[1,1,1])
    x,y,z,w=q
    r=np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
    M[:3,:3]=r*np.array(s);M[:3,3]=t;return M

CELL=.5
def scan(f):
    ms=load(f);boxes=[];draw=[]
    for n,(V,T,nd) in ms.items():
        W=(mat(nd)@np.c_[V,np.ones(len(V))].T).T[:,:3]
        if n.startswith('COL_MESH'): continue
        elif n.startswith('COL_'): boxes.append((n,W.min(0),W.max(0)))
        elif n.upper() in('LOD1','LOD2'): continue
        else: draw.append((n,W,T))
    cells={}
    for n,W,T in draw:
        a=W[T[:,0]];b=W[T[:,1]];c=W[T[:,2]]
        N=np.cross(b-a,c-a);A=np.linalg.norm(N,axis=1);ok=A>1e-6
        a,b,c,N,A=a[ok],b[ok],c[ok],N[ok]/A[ok][:,None],A[ok]/2
        ymin=np.minimum(np.minimum(a[:,1],b[:,1]),c[:,1]);ymax=np.maximum(np.maximum(a[:,1],b[:,1]),c[:,1])
        for i in np.where((abs(N[:,1])<.5)&(ymin<1.6)&(ymax>.5))[0]:
            L=max(np.linalg.norm(b[i]-a[i]),np.linalg.norm(c[i]-a[i]),np.linalg.norm(c[i]-b[i]))
            k=min(400,max(2,int(L/.2)))
            g=[(u,v) for u in range(k) for v in range(k-u)]
            U=np.array([(u+.33)/k for u,v in g]);Vv=np.array([(v+.33)/k for u,v in g])
            P=a[i]+(b[i]-a[i])*U[:,None]+(c[i]-a[i])*Vv[:,None]
            w=A[i]/(k*k/2)
            P=P[(P[:,1]>.45)&(P[:,1]<1.6)]
            for B in boxes:
                if len(P)==0: break
                P=P[~((P>=B[1]-.3)&(P<=B[2]+.3)).all(1)]
            for p in P:
                key=(int(np.floor(p[0]/CELL)),int(np.floor(p[2]/CELL)))
                e=cells.setdefault(key,[0,p.copy(),p.copy()])
                e[0]+=w;e[1]=np.minimum(e[1],p);e[2]=np.maximum(e[2],p)
    occ={k:v for k,v in cells.items() if v[0]>.18}
    left=set(occ);out=[]
    while left:
        x,z=min(left,key=lambda q:(q[1],q[0]));best=None
        for wide in (True,False):
            w=h=1
            if wide:
                while (x+w,z) in left:w+=1
                while all((x+i,z+h) in left for i in range(w)):h+=1
            else:
                while (x,z+h) in left:h+=1
                while all((x+w,z+i) in left for i in range(h)):w+=1
            if best is None or w*h>best[0]*best[1]:best=(w,h)
        ks=[(x+i,z+j) for i in range(best[0]) for j in range(best[1])]
        left-=set(ks)
        lo=np.min([occ[k][1] for k in ks],0);hi=np.max([occ[k][2] for k in ks],0);ar=sum(occ[k][0] for k in ks)
        out.append((lo,hi,ar))
    return out


# The rides turn: their walls are not where the file says.
RIDES = {"marina_carousel", "marina_wheel"}
LANDMARKS = ["kapaleeshwarar-temple", "ripon-building", "chennai-lighthouse", "chennai-central", "chennai-egmore", "anna-nagar-tower", "generic-mall-royapettah"]
MIN_AREA = 0.9
THIN = 0.12


def solids(f):
    out = []
    for lo, hi, area in scan(f):
        if area < MIN_AREA or lo[1] > 1.1:
            continue
        lo, hi = lo.copy(), hi.copy()
        lo[1] = 0.0
        hi[1] = 2.2 if hi[1] > 1.4 else hi[1] + 0.05
        for k in (0, 2):
            if hi[k] - lo[k] < THIN:
                m = (hi[k] + lo[k]) / 2
                lo[k], hi[k] = m - THIN / 2, m + THIN / 2
        out.append([round(float(v), 2) for v in (*lo, *(hi - lo))])
    return out


if __name__ == "__main__":
    doc = {"note": "Boxes [x, y, z, width, height, depth] in the model's space; written by tools/places/extra_solids.py", "places": {}, "landmarks": {}}
    for f in sorted(glob.glob("assets/places/*.glb")):
        name = os.path.basename(f)[:-4]
        if name not in RIDES:
            doc["places"][name] = solids(f)
    for name in LANDMARKS:
        boxes = solids(f"assets/landmarks/{name}/{name}.glb")
        if boxes:
            doc["landmarks"][name] = boxes
    for k in ("places", "landmarks"):
        for n, b in doc[k].items():
            print(k, n, len(b))
    text = json.dumps(doc, separators=(",", ":")) + "\n"
    if "--check" in sys.argv:
        sys.exit(0 if open("data/places/extra_solids.json", encoding="utf8").read() == text else 1)
    open("data/places/extra_solids.json", "w", encoding="utf8", newline="\n").write(text)
