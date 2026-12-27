"""Bit-exact integer reference of the FPGA design: centered model and causal stream model."""
import numpy as np

def median3(img):
    p = np.pad(img, 1, mode="edge")
    return np.partition(np.stack([p[i:i+img.shape[0], j:j+img.shape[1]] for i in range(3) for j in range(3)]), 4, axis=0)[4].astype(np.uint8)

def sobel(med):
    p = np.pad(med, 1, mode="edge").astype(int)
    q = [p[i:i+med.shape[0], j:j+med.shape[1]] for i in range(3) for j in range(3)]
    gx = q[2]+2*q[5]+q[8]-q[0]-2*q[3]-q[6]; gy = q[0]+2*q[1]+q[2]-q[6]-2*q[7]-q[8]
    ax, ay = abs(gx), abs(gy); g = np.minimum(255, (ax+ay) >> 1)
    d = np.where(12*ay <= 5*ax, 0, np.where(12*ax <= 5*ay, 1, np.where(gx*gy >= 0, 2, 3)))
    return g.astype(np.uint8), d

def nms(g, d):
    p = np.pad(g, 1)
    q = [p[i:i+g.shape[0], j:j+g.shape[1]] for i in range(3) for j in range(3)]
    n1 = np.choose(d, [q[3], q[1], q[2], q[0]]); n2 = np.choose(d, [q[5], q[7], q[6], q[8]])
    return np.where((g >= n1) & (g >= n2), g, 0).astype(np.uint8)

def otsu(thin, floor=10, prev_t=40):
    h = [int(v) for v in np.bincount(np.asarray(thin).ravel(), minlength=256)]; h[0] = 0
    ns, st = sum(h), sum(k*v for k, v in enumerate(h)); w = s = 0; best = None
    for t in range(1, 255):
        w += h[t]; s += t*h[t]
        if w == 0 or w == ns: continue
        d2, b = (ns*s - w*st)**2, w*(ns-w)
        if best is None or d2*best[1] > best[0]*b: best = (d2, b, t)
    return prev_t if best is None else max(best[2]+1, floor)

def centered(img, prev_t=40):
    thin = nms(*sobel(median3(img))); t = otsu(thin, prev_t=prev_t)
    return thin, t

def stream(img, prev_t=40):
    """What the RTL emits: center (x-3, y-3) at position (x, y); zero until x,y >= 6."""
    thin = nms(*sobel(median3(img))); out = np.zeros_like(thin); out[6:, 6:] = thin[3:-3, 3:-3]
    return out, otsu(out, prev_t=prev_t)
