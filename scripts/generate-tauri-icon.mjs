import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';

const outDir = path.resolve('src-tauri', 'icons');
fs.mkdirSync(outDir, { recursive: true });
const outFile = path.join(outDir, 'icon.png');

// Prefer the real custom AniSere app icon generated for the app
const customIcon = path.resolve('public', 'assets', 'anisere-icon.png');
if (fs.existsSync(customIcon) && fs.statSync(customIcon).size > 1000) {
  fs.copyFileSync(customIcon, outFile);
  console.log(`Copied custom AniSere icon: ${outFile} (${fs.statSync(outFile).size} bytes)`);
  process.exit(0);
}

// Fallback procedural 512x512 RGBA PNG (only used if custom icon is missing)
const W = 512;
const H = 512;
const raw = Buffer.alloc((W * 4 + 1) * H);

for (let y = 0; y < H; y++) {
  const row = y * (W * 4 + 1);
  raw[row] = 0;
  for (let x = 0; x < W; x++) {
    const px = row + 1 + x * 4;
    const dx = (x - 256) / 256;
    const dy = (y - 256) / 256;
    const r = Math.hypot(dx, dy);

    let R = 9;
    let G = 11;
    let B = 16;

    if (Math.abs(dx) < 0.85 && Math.abs(dy) < 0.85) {
      R = 20;
      G = 24;
      B = 33;
    }

    const tx = dx + 0.22;
    if (dy >= -0.38 && dy <= 0.38 && tx >= 0 && tx <= (0.38 - Math.abs(dy)) * 1.45) {
      R = 229;
      G = 72;
      B = 77;
    }

    if (r > 0.82 && r < 0.89) {
      R = 255;
      G = 181;
      B = 71;
    }

    raw[px] = R;
    raw[px + 1] = G;
    raw[px + 2] = B;
    raw[px + 3] = 255;
  }
}

function crc32(buf) {
  let c = ~0;
  for (let i = 0; i < buf.length; i++) {
    c ^= buf[i];
    for (let k = 0; k < 8; k++) {
      c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
    }
  }
  return (~c) >>> 0;
}

function makeChunk(type, data) {
  const len = Buffer.alloc(4);
  len.writeUInt32BE(data.length, 0);
  const typeBuf = Buffer.from(type, 'ascii');
  const crcBuf = Buffer.alloc(4);
  crcBuf.writeUInt32BE(crc32(Buffer.concat([typeBuf, data])), 0);
  return Buffer.concat([len, typeBuf, data, crcBuf]);
}

const ihdr = Buffer.alloc(13);
ihdr.writeUInt32BE(W, 0);
ihdr.writeUInt32BE(H, 4);
ihdr[8] = 8;
ihdr[9] = 6;
ihdr[10] = 0;
ihdr[11] = 0;
ihdr[12] = 0;

const signature = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
const idat = zlib.deflateSync(raw, { level: 6 });
const png = Buffer.concat([
  signature,
  makeChunk('IHDR', ihdr),
  makeChunk('IDAT', idat),
  makeChunk('IEND', Buffer.alloc(0)),
]);

fs.writeFileSync(outFile, png);
console.log(`Generated fallback 512x512 RGBA PNG: ${outFile} (${png.length} bytes)`);
