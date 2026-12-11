# Step 4 of make_junk_parts.py: write junk_parts.glb (run in its work folder).
import numpy as np, json, struct, cv2
parts=np.load('parts.npy',allow_pickle=True).item()
S=4.5
def corner_normals(V,F,ang=40):
    fn=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]])
    fa=np.linalg.norm(fn,axis=1,keepdims=True); fu=fn/np.maximum(fa,1e-12)
    cos=np.cos(np.radians(ang))
    adj=[[] for _ in range(len(V))]
    for fi,f in enumerate(F):
        for v in f: adj[v].append(fi)
    N=np.zeros((len(F),3,3))
    for fi,f in enumerate(F):
        for k,v in enumerate(f):
            ids=np.array(adj[v]); ok=ids[(fu[ids]@fu[fi])>cos]
            n=fn[ok].sum(0); N[fi,k]=n/max(np.linalg.norm(n),1e-12)
    return N
bin_=bytearray(); views=[]; accs=[]; meshes=[]; nodes=[]
def add_view(data,target=None):
    while len(bin_)%4: bin_.append(0)
    off=len(bin_); bin_.extend(data)
    v={'buffer':0,'byteOffset':off,'byteLength':len(data)}
    if target: v['target']=target
    views.append(v); return len(views)-1
def add_acc(arr,ctype,typ,target,minmax=False):
    vi=add_view(arr.tobytes(),target)
    a={'bufferView':vi,'componentType':ctype,'count':len(arr),'type':typ}
    if minmax: a['min']=arr.min(0).tolist(); a['max']=arr.max(0).tolist()
    accs.append(a); return len(accs)-1
info={}
tot=0
for pid in sorted(parts):
    p=parts[pid]; V=p['v']; F=p['f']; WT=p['wt'].reshape(-1,3,2)
    N=corner_normals(V,F)
    # sheet -> godot: (x, z, -y)
    P=V[F].reshape(-1,3); P=np.stack([P[:,0],P[:,2],-P[:,1]],1)
    Nn=N.reshape(-1,3); Nn=np.stack([Nn[:,0],Nn[:,2],-Nn[:,1]],1)
    lo=P.min(0); hi=P.max(0); c=(lo+hi)/2
    P=(P-np.array([c[0],lo[1],c[2]]))*S
    UV=WT.reshape(-1,2).copy(); UV[:,1]=1-UV[:,1]
    # dedupe corners
    key=np.concatenate([P.round(5),Nn.round(3),UV.round(5)],1)
    u,first,inv=np.unique(key,axis=0,return_index=True,return_inverse=True)
    P=P[first].astype(np.float32); Nn=Nn[first].astype(np.float32); UV=UV[first].astype(np.float32)
    I=inv.reshape(-1).astype(np.uint16 if len(P)<65535 else np.uint32)
    # godot front faces clockwise: glTF is CCW; Godot importer handles that. keep glTF CCW: check orientation vs normal
    tri=I.reshape(-1,3)
    fn=np.cross(P[tri[:,1]]-P[tri[:,0]],P[tri[:,2]]-P[tri[:,0]])
    agree=(np.einsum('ij,ij->i',fn,Nn[tri[:,0]])>0).mean()
    if agree<0.5: tri=tri[:,[0,2,1]]; I=tri.reshape(-1)
    pa=add_acc(P,5126,'VEC3',34962,True); na=add_acc(Nn,5126,'VEC3',34962); ta=add_acc(UV,5126,'VEC2',34962)
    ia=add_acc(I,5123 if I.dtype==np.uint16 else 5125,'SCALAR',34963)
    meshes.append({'name':'part_%02d'%pid,'primitives':[{'attributes':{'POSITION':pa,'NORMAL':na,'TEXCOORD_0':ta},'indices':ia,'material':0}]})
    nodes.append({'name':'part_%02d'%pid,'mesh':len(meshes)-1,'translation':[float((pid-1)%8*1.6),0.0,float((pid-1)//8*1.6)]})
    size=(hi-lo)*S; info['part_%02d'%pid]=dict(size=[round(float(x),3) for x in size],tris=len(tri),agree=round(float(agree),2))
    tot+=len(tri)
# textures
def enc(path,size,ext,q=90):
    im=cv2.imread(path); im=cv2.resize(im,(size,size),interpolation=cv2.INTER_AREA)
    ok,b=cv2.imencode('.'+ext,im,[cv2.IMWRITE_JPEG_QUALITY,q]) ; return b.tobytes()
imgs=[('image/jpeg',enc('tex0.jpg',2048,'jpg',90)),('image/jpeg',enc('tex1.png',1024,'jpg',92)),('image/jpeg',enc('tex2.png',2048,'jpg',94))]
images=[]
for mt,b in imgs: images.append({'mimeType':mt,'bufferView':add_view(b)})
while len(bin_)%4: bin_.append(0)
g={'asset':{'version':'2.0','generator':'kestrels-hope junk split'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],
 'nodes':nodes,'meshes':meshes,'accessors':accs,'bufferViews':views,'buffers':[{'byteLength':len(bin_)}],
 'images':images,'samplers':[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],
 'textures':[{'sampler':0,'source':i} for i in range(3)],
 'materials':[{'name':'junk_metal','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicRoughnessTexture':{'index':1},'metallicFactor':1.0,'roughnessFactor':1.0},'normalTexture':{'index':2}}]}
js=json.dumps(g,separators=(',',':')).encode()
while len(js)%4: js+=b' '
out=struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(bin_))+struct.pack('<II',len(js),0x4E4F534A)+js+struct.pack('<II',len(bin_),0x004E4942)+bin_
open('junk_parts.glb','wb').write(out)
json.dump(info,open('parts_info.json','w'),indent=0)
print(len(out)/1e6,'MB',tot,'tris', min(v['agree'] for v in info.values()))
