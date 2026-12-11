// Suong khoi the tich mem tan deu khap man hinh nhu khoi huong tram lan
// khap phong: khong vet, khong soi, khong duong net thang nao doc duoc.
// Mat do la nhieu FBM dang huong qua domain warp hai lop, nen khoi chi la
// nhung khoi mem loang mo cuon troi cham: noi thon gan nhu trong, noi dam
// sang len ro rang de thay chuyen dong khi de yen, khong phai mot lop
// xam deu tinh. Khong gradient theo chieu cao, khong mang tinh o day/le:
// moi diem tren man hinh deu cung mot truong khoi dang chuyen dong.
// Alpha toi da 0.85 * (0.012 + 0.26) = 0.23 o loi dam nhat, phan lon
// man hinh duoi 0.12 nen khong che la/chu/bia.
// Uniforms (Dart set theo thu tu khai bao): uPhase, uResX, uResY, uIntensity.
// uPhase chay 0..2pi trong 120 giay roi lap: moi chuyen dong chi phu
// thuoc sin/cos(uPhase) va boi so nguyen cua no nen diem noi vong lap
// lien mach tuyet doi, khong giat, khong nhay hinh.
uniform float uPhase;
uniform float uResX;
uniform float uResY;
uniform float uIntensity;

const float kAlphaFloor = 0.012;
const float kAlphaRange = 0.26;

float hash21(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

// Value noise mem: noi suy smoothstep hai chieu nhu nhau, khong keo dai
// theo truc nao nen khong the tao soi/doc/ngang.
float valueNoise(vec2 p) {
  vec2 cell = floor(p);
  vec2 f = fract(p);
  vec2 u = f * f * (3.0 - 2.0 * f);
  float a = hash21(cell);
  float b = hash21(cell + vec2(1.0, 0.0));
  float c = hash21(cell + vec2(0.0, 1.0));
  float d = hash21(cell + vec2(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// FBM 4 octave, moi octave xoay de pha moi huong uu tien con sot.
float fbm(vec2 p) {
  float value = 0.0;
  float amplitude = 0.5;
  mat2 rotate = mat2(0.80, 0.60, -0.60, 0.80);
  for (int i = 0; i < 4; i++) {
    value += amplitude * valueNoise(p);
    p = rotate * p * 2.02 + vec2(11.3, 7.9);
    amplitude *= 0.55;
  }
  return value;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / vec2(uResX, uResY);
  float aspect = uResX / uResY;
  // Toa do dang huong: mot don vi x bang mot don vi y tren man hinh that,
  // khoi khong bi keo thanh soi o bat ky ti le khung hinh nao.
  vec2 p = vec2(uv.x * aspect, uv.y);

  // Hai quy dao tron nguoc chieu: lop sau troi mot vong/120s, lop trong
  // cuon hai vong/120s, ca hai deu lien mach khi lap.
  vec2 orbitSlow = vec2(cos(uPhase), sin(uPhase));
  vec2 orbitFast = vec2(sin(2.0 * uPhase + 1.7), cos(2.0 * uPhase + 0.6));

  vec2 base = p * 2.3;
  // Domain warp hai tang voi bien do lon: truong khoi tu uon theo chinh
  // no, cac khoi dam/mo cuon va doi hinh thay ro trong vai chuc giay.
  vec2 warpA = vec2(
    fbm(base + orbitSlow * 0.65),
    fbm(base + vec2(5.2, 1.3) - orbitSlow * 0.55)
  );
  vec2 warpB = vec2(
    fbm(base + 2.2 * warpA + vec2(1.7, 9.2) + orbitFast * 0.42),
    fbm(base + 2.2 * warpA + vec2(8.3, 2.8) - orbitFast * 0.36)
  );
  float detail = fbm(base + 2.4 * warpB - orbitSlow * 0.85);
  // Lop khoi rong o tan so thap: vung dam/mo lon bao phu ca phong, troi
  // nguoc lop chi tiet de thay do sau the tich.
  float broad = fbm(p * 1.05 + vec2(3.1, 7.4) + orbitSlow * 0.45);

  float density = smoothstep(0.46, 0.92, detail * 0.78 + broad * 0.34);
  float alpha = uIntensity * (kAlphaFloor + kAlphaRange * pow(density, 1.35));

  // Mau khoi tram am, sang dan noi khoi dam hon; khong doi mau theo
  // chieu cao nen khong co dai mau tinh nao.
  vec3 thin = vec3(0.72, 0.74, 0.72);
  vec3 dense = vec3(0.92, 0.88, 0.80);
  vec3 col = mix(thin, dense, density);
  fragColor = vec4(col, alpha);
}
