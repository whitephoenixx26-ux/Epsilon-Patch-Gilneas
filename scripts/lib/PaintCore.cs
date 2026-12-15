// Calculs par pixel de paint-terrain.ps1 (compile via Add-Type).
using System;

public static class PaintCore
{
    static bool InPoly(double x, double z, double[] poly)
    {
        bool inside = false; int n = poly.Length / 2;
        for (int i = 0, j = n - 1; i < n; j = i++)
        {
            double xi = poly[2 * i], zi = poly[2 * i + 1], xj = poly[2 * j], zj = poly[2 * j + 1];
            if (((zi > z) != (zj > z)) && (x < (xj - xi) * (z - zi) / (zj - zi) + xi)) inside = !inside;
        }
        return inside;
    }

    static double SegDist(double x, double z, double ax, double az, double bx, double bz)
    {
        double dx = bx - ax, dz = bz - az, l2 = dx * dx + dz * dz;
        double t = l2 > 0 ? ((x - ax) * dx + (z - az) * dz) / l2 : 0;
        if (t < 0) t = 0; else if (t > 1) t = 1;
        double px = ax + t * dx - x, pz = az + t * dz - z;
        return Math.Sqrt(px * px + pz * pz);
    }

    static double Smooth(double u) { if (u < 0) u = 0; if (u > 1) u = 1; return u * u * (3 - 2 * u); }

    // Retourne rk[4096] et pw[4096] (poids roche et chemin) pour un chunk.
    // slope : 9x9 pentes (degres) aux sommets exterieurs, [r*9+c]
    // segs  : x1,z1,x2,z2,... (segments du sentier proches du chunk), area : x,z,... (polygone)
    // dist  : champ de distance (unites de grille) ou null ; distNy, gx0c, gy0c, half : sa geometrie
    public static double[][] Masks(double[] slope, double X0, double Z0, double px,
        double[] area, double feather, double rockFrom, double rockTo, double rockMax, double rockVar,
        double[] segs, double pathWidth, double pathSoft, double pathNoise,
        double[] dist, int distNy, int gx0c, int gy0c, double half)
    {
        var rk = new double[4096]; var pw = new double[4096];
        int na = area.Length / 2;
        for (int y = 0; y < 64; y++)
            for (int x = 0; x < 64; x++)
            {
                int p = y * 64 + x; double wx = X0 + (x + 0.5) * px, wz = Z0 + (y + 0.5) * px;
                if (!InPoly(wx, wz, area)) continue;
                double fx = (x + 0.5) / 8, fy = (y + 0.5) / 8; int c0 = Math.Min(7, (int)fx), r0 = Math.Min(7, (int)fy);
                double u = fx - c0, v = fy - r0;
                double s = slope[r0 * 9 + c0] * (1 - u) * (1 - v) + slope[r0 * 9 + c0 + 1] * u * (1 - v) + slope[(r0 + 1) * 9 + c0] * (1 - u) * v + slope[(r0 + 1) * 9 + c0 + 1] * u * v;
                double r = Smooth((s - rockFrom) / (rockTo - rockFrom));
                if (r > 0)
                {
                    double ed = 1e9;
                    for (int k = 0; k < na; k++) { int k2 = (k + 1) % na; ed = Math.Min(ed, SegDist(wx, wz, area[2 * k], area[2 * k + 1], area[2 * k2], area[2 * k2 + 1])); }
                    double fe = Smooth(ed / feather);
                    if (dist != null)
                    {
                        double fa = wz / half - gx0c, fb = wx / half - gy0c; int a0 = (int)Math.Floor(fa), b0 = (int)Math.Floor(fb);
                        double ua = fa - a0, ub = fb - b0; int i0 = a0 * distNy + b0;
                        double dm = (dist[i0] * (1 - ua) * (1 - ub) + dist[i0 + distNy] * ua * (1 - ub) + dist[i0 + 1] * (1 - ua) * ub + dist[i0 + distNy + 1] * ua * ub) * half;
                        fe *= Smooth(1 - (dm - 1.5) / (feather - 1.5));
                    }
                    double nz = (Math.Sin(wx * 0.31 + wz * 0.17) + Math.Sin(wx * 0.11 - wz * 0.29 + 1.7) + Math.Sin((wx + wz) * 0.53)) / 3;
                    r *= fe * (rockMax - rockVar * (0.5 + 0.5 * nz));
                }
                double w = 0;
                if (segs != null && segs.Length >= 4)
                {
                    double d = 1e9;
                    for (int k = 0; k + 3 < segs.Length; k += 4) d = Math.Min(d, SegDist(wx, wz, segs[k], segs[k + 1], segs[k + 2], segs[k + 3]));
                    double edge = pathWidth / 2 + pathNoise * pathSoft * (Math.Sin(wx * 0.9) + Math.Sin(wz * 1.3));
                    if (d < edge + pathSoft) w = Math.Max(0, Math.Min(1, (edge + pathSoft - d) / pathSoft));
                }
                rk[p] = r * (1 - w); pw[p] = w;
            }
        return new double[][] { rk, pw };
    }

    // Poids actuels a partir des alphas (layer 0 = base). alphas[k] pour k>=1 (64x64 octets).
    public static double[][] Weights(byte[][] alphas, int n)
    {
        var W = new double[n][]; for (int k = 0; k < n; k++) W[k] = new double[4096];
        for (int p = 0; p < 4096; p++)
        {
            double rest = 1;
            for (int k = n - 1; k >= 1; k--) { double a = alphas[k][p] / 255.0; W[k][p] += rest * a; rest *= 1 - a; }
            W[0][p] += rest;
        }
        return W;
    }

    // Melange : W (textures) <- W*(1-rk-pw) + rk sur rockIdx + pw sur pathIdx. Retourne le nombre de pixels touches.
    public static int Mix(double[][] W, int rockIdx, int pathIdx, double[] rk, double[] pw)
    {
        int touched = 0;
        for (int p = 0; p < 4096; p++)
        {
            if (rk[p] <= 0 && pw[p] <= 0) continue;
            touched++;
            double keep = 1 - rk[p] - pw[p], tot = 0;
            for (int k = 0; k < W.Length; k++) tot += W[k][p];
            for (int k = 0; k < W.Length; k++) W[k][p] = tot > 0 ? W[k][p] / tot * keep : 0;
            W[rockIdx][p] += rk[p]; if (pathIdx >= 0) W[pathIdx][p] += pw[p];
        }
        return touched;
    }

    public static double Sum(double[] a) { double s = 0; foreach (var v in a) s += v; return s; }

    // Retire la texture d'indice drop en redistribuant son poids sur keepIdx.
    public static void Redistribute(double[][] W, int drop, int[] keepIdx)
    {
        for (int p = 0; p < 4096; p++)
        {
            double w0 = W[drop][p]; if (w0 <= 0) continue;
            double rest = 0; foreach (int k in keepIdx) rest += W[k][p];
            foreach (int k in keepIdx) W[k][p] += rest > 0 ? w0 * W[k][p] / rest : w0 / keepIdx.Length;
            W[drop][p] = 0;
        }
    }

    // Encode les alphas des calques 1..n-1 a partir des poids ordonnes.
    public static byte[][] Encode(double[][] Wo)
    {
        int n = Wo.Length; var res = new byte[Math.Max(0, n - 1)][];
        for (int j = 1; j < n; j++)
        {
            var a = new byte[4096];
            for (int p = 0; p < 4096; p++)
            {
                double cum = 0; for (int i = 0; i <= j; i++) cum += Wo[i][p];
                double v = cum > 1e-6 ? Wo[j][p] / cum : 0; if (v < 0) v = 0; if (v > 1) v = 1;
                a[p] = (byte)Math.Round(255 * v);
            }
            res[j - 1] = a;
        }
        return res;
    }
}
