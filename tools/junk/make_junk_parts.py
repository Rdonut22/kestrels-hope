"""Cut the user's greeble sheet (one big Meshy mesh of many parts laid out
flat) into separate low-poly parts for the junk piles. See world/junk/README.md.

    python3 tools/junk/make_junk_parts.py <in.glb> <out.glb>

Needs numpy, opencv-python, pymeshlab (libOpenGL.so.0 for its plugins)."""
import json, struct, sys, os, shutil, tempfile
import numpy as np, cv2

src, dst = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
work = tempfile.mkdtemp()
here = os.path.dirname(os.path.abspath(__file__))

# 1. Unpack the glb: positions, UVs, indices and the three textures.
f = open(src, 'rb'); f.read(12)
cl, _ = struct.unpack('<II', f.read(8)); j = json.loads(f.read(cl))
bl, _ = struct.unpack('<II', f.read(8)); b = f.read(bl)
def view(i):
    v = j['bufferViews'][i]; o = v.get('byteOffset', 0); return b[o:o + v['byteLength']]
def acc(i):
    a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]
    dt = {5126: np.float32, 5125: np.uint32, 5123: np.uint16}[a['componentType']]
    n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3}[a['type']]
    r = np.frombuffer(b, dt, a['count'] * n, v.get('byteOffset', 0) + a.get('byteOffset', 0))
    return r.reshape(a['count'], n) if n > 1 else r
names = ['tex0.jpg', 'tex1.png', 'tex2.png']
for k, im in enumerate(j['images']):
    open(os.path.join(work, names[k]), 'wb').write(view(im['bufferView']))
p = j['meshes'][0]['primitives'][0]
pos = acc(p['attributes']['POSITION']); idx = acc(p['indices']).reshape(-1, 3)
np.save(os.path.join(work, 'pos.npy'), pos)
np.save(os.path.join(work, 'uv.npy'), acc(p['attributes']['TEXCOORD_0']))
np.save(os.path.join(work, 'idx.npy'), idx)

# 2. Label the parts by their outlines seen from above (the sheet is the
# XY plane), and give each triangle its part.
W = 900; s = W / 1.9; H = int(1.2 * s)
x = ((pos[:, 0] + 0.95) * s).astype(int).clip(0, W - 1); y = ((0.6 - pos[:, 1]) * s).astype(int).clip(0, H - 1)
m = np.zeros((H, W), np.uint8); m[y, x] = 255
m = cv2.dilate(m, np.ones((3, 3), np.uint8), iterations=2)
n, lab, _, _ = cv2.connectedComponentsWithStats(m)
c = (pos[idx[:, 0]] + pos[idx[:, 1]] + pos[idx[:, 2]]) / 3
cx = ((c[:, 0] + 0.95) * s).astype(int).clip(0, W - 1); cy = ((0.6 - c[:, 1]) * s).astype(int).clip(0, H - 1)
np.save(os.path.join(work, 'trilab.npy'), lab[cy, cx])
print(n - 1, 'parts')

# 3. Simplify each part, 4. write the glb (the two scripts beside this one).
os.chdir(work)
for script in ['split_greebles.py', 'write_junk_glb.py']:
    exec(compile(open(os.path.join(here, script)).read(), script, 'exec'), {'__name__': '__main__'})
os.replace(os.path.join(work, 'junk_parts.glb'), dst)
