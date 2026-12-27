// The app's star patterns (ios/Shared/Pattern.swift), drawn on a canvas.
// Regular polygons cover the plane; from the middle of each edge two lines go
// inward at a contact angle until they meet, and every polygon becomes a star.
const STYLES = {
  fajr: { tiling: "hexagons", degrees: 58, tile: 70, detail: 1, band: 4, color: "#185e85" },
  dhuhr: { tiling: "rosettes", degrees: 60, tile: 84, detail: 2, band: 5, color: "#905000" },
  asr: { tiling: "octagons", degrees: 62, tile: 76, detail: 2, band: 5, color: "#076551" },
  maghrib: { tiling: "weave", degrees: 54, tile: 92, detail: 3, band: 4, color: "#a13835" },
  isha: { tiling: "rosettes", degrees: 70, tile: 100, detail: 3, band: 3.5, color: "#553b88" },
};
const { PI, cos, sin, tan, sqrt, min, ceil } = Math;

function tiles(tiling, width, height, t) {
  const out = [];
  const add = (x, y, sides, apothem, rotation = 0, filler = false) => out.push({ x, y, sides, apothem, rotation, filler });
  const columns = ceil(width / t) + 1, rows = ceil(height / t) + 1;
  const lattice = (visit) => {
    const rise = (t * sqrt(3)) / 2;
    for (let r = -1; r <= height / rise + 1; r++)
      for (let c = -1; c <= columns; c++) visit(c * t + (r % 2 ? t / 2 : 0), r * rise);
  };
  const triangles = (x, y, apothem) => {
    for (const a of [PI / 6, PI / 2]) add(x + (t / sqrt(3)) * cos(a), y + (t / sqrt(3)) * sin(a), 3, apothem, a + PI, true);
  };
  if (tiling === "hexagons") lattice((x, y) => add(x, y, 6, t / 2));
  if (tiling === "rosettes") lattice((x, y) => { add(x, y, 12, t / 2); triangles(x, y, (t * tan(PI / 12)) / (2 * sqrt(3))); });
  if (tiling === "weave") lattice((x, y) => { add(x, y, 6, (t * sqrt(3)) / 4, PI / 6); triangles(x, y, t / (4 * sqrt(3))); });
  if (tiling === "octagons")
    for (let r = 0; r <= rows; r++)
      for (let c = 0; c <= columns; c++) {
        add(c * t, r * t, 8, t / 2);
        add(c * t + t / 2, r * t + t / 2, 4, (t * tan(PI / 8)) / 2, PI / 4, true);
      }
  return out;
}

function star(path, tile, degrees, scale = 1) {
  const angle = ((tile.sides === 3 ? min(degrees, 50) : degrees) * PI) / 180;
  const step = (2 * PI) / tile.sides;
  const outer = scale * tile.apothem, inner = (outer * cos(angle)) / cos(PI / tile.sides - angle);
  for (let i = 0; i < tile.sides; i++) {
    const a = tile.rotation + i * step, b = a + step / 2;
    path[i ? "lineTo" : "moveTo"](tile.x + outer * cos(a), tile.y + outer * sin(a));
    path.lineTo(tile.x + inner * cos(b), tile.y + inner * sin(b));
  }
  path.closePath();
}

export function drawPattern(canvas, prayer, { zoom = 1, strength = 0.3 } = {}) {
  const style = STYLES[prayer];
  const ratio = window.devicePixelRatio || 1;
  const width = canvas.clientWidth, height = canvas.clientHeight;
  canvas.width = width * ratio;
  canvas.height = height * ratio;
  const c = canvas.getContext("2d");
  c.scale(ratio * zoom, ratio * zoom);
  c.fillStyle = style.color;
  c.fillRect(0, 0, width, height);
  const large = new Path2D(), small = new Path2D(), gold = new Path2D(), pale = new Path2D(), hearts = new Path2D(), outline = new Path2D();
  for (const tile of tiles(style.tiling, width / zoom, height / zoom, style.tile)) {
    star(tile.filler ? small : large, tile, style.degrees);
    star(outline, tile, style.degrees);
    if (tile.sides < 6) continue;
    for (let echo = 1; echo <= style.detail; echo++) {
      const scale = 1 - (echo * 0.78) / (style.detail + 1);
      star(echo % 2 ? gold : pale, tile, style.degrees, scale);
      if (echo === style.detail) star(hearts, tile, style.degrees, scale);
    }
  }
  const white = (a) => `rgb(255 255 255 / ${min(1, a)})`;
  const paint = (path, fill) => { c.fillStyle = fill; c.fill(path); };
  const line = (path, stroke, w) => { c.strokeStyle = stroke; c.lineWidth = w; c.stroke(path); };
  c.lineJoin = "round";
  paint(large, white(strength * 0.5));
  paint(small, `rgb(47 143 208 / ${strength * 0.9})`);
  paint(hearts, `rgb(47 143 208 / ${strength * 0.8})`);
  line(gold, `rgb(242 182 50 / ${strength * 1.3})`, 1);
  line(pale, white(strength * 1.3), 1);
  line(outline, white(strength * 2.2), style.band);
  line(outline, style.color, Math.max(0.6, style.band - 2.4));
}

/** Draws every canvas marked data-prayer, and again when its size changes. */
export function drawAll(options) {
  const observer = new ResizeObserver((entries) => entries.forEach(({ target }) => drawPattern(target, target.dataset.prayer, options)));
  document.querySelectorAll("canvas[data-prayer]").forEach((canvas) => observer.observe(canvas));
}
