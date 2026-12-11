# Step 3 of make_junk_parts.py: simplify each part (run in its work folder).
import numpy as np, pymeshlab, json, sys
pos=np.load('pos.npy').astype(np.float64); uv=np.load('uv.npy').astype(np.float64)
idx=np.load('idx.npy'); tl=np.load('trilab.npy')
out={}
for part in range(1,tl.max()+1):
    f=idx[tl==part]
    vs,inv=np.unique(f.ravel(),return_inverse=True)
    F=inv.reshape(-1,3).astype(np.int32)
    V=pos[vs]; T=uv[vs]
    ms=pymeshlab.MeshSet()
    m=pymeshlab.Mesh(vertex_matrix=V,face_matrix=F,v_tex_coords_matrix=T)
    ms.add_mesh(m)
    ms.compute_texcoord_transfer_vertex_to_wedge()
    ms.meshing_remove_duplicate_vertices()
    ext=V.max(0)-V.min(0)
    area=ext[0]*ext[1]
    target=int(np.clip(area/0.06*1400,220,1400))
    ms.meshing_decimation_quadric_edge_collapse_with_texture(targetfacenum=target,qualitythr=0.5,preserveboundary=True,boundaryweight=2.0,optimalplacement=True,preservenormal=True,planarquadric=True)
    mm=ms.current_mesh()
    out[part]=dict(v=mm.vertex_matrix(),f=mm.face_matrix(),wt=mm.wedge_tex_coord_matrix())
    print(part,len(F),'->',mm.face_number(),flush=True)
np.save('parts.npy',out,allow_pickle=True)
