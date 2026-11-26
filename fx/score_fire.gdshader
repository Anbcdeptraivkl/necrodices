shader_type canvas_item;
// Burning score box (D-P02, after Balatro's flaming chips / mult): the fire grows out of the box's
// top edge. The rect covers `fire_h` rows above the box plus the box's top outline row, which the
// fire paints in the face colour, so box and flames share one N0 outline. Nothing is drawn inside
// the box: the number stays clear.
// Shape: a height per column, so the fire is always one solid piece (no floating pixels, no holes).
// A column burns up to the highest row of a rising value-noise field reached without two empty rows
// in a row. Tongues sit on a `cell`-px grid (big and small alternate, each bobs and sways): the
// field leans up at their centres, and columns between them dip up to `dip` rows, so the top never
// turns into a long flat shelf. Notches up to 2 px are filled, 1 px needles clipped, and the box's
// corner cut, continued upward, limits every column (the corners close in one line). At `tip_max`
// the field can no longer burn, so the tallest column is 7 rows and nothing is cut flat by the
// rect. Colours by shape: face rim, a `band`-row mid layer, hot core at the roots.
// A CPU copy of this file (3 heats x 400 frames x 2 seeds) found no floating pixel, no hole and
// nothing on the rect's top row. One fragment is one virtual pixel; alpha is 0 or 1; time steps at
// `fps`.

uniform vec2 size_px = vec2(48.0, 11.0);
uniform float fire_h = 10.0;
uniform float tip_max = 7.5;
uniform float chamfer = 2.0;
uniform float shoulder = 1.0;
uniform float spike = 1.0;
uniform float band = 3.0;
uniform float cell = 7.0;
uniform float dip = 3.0;
uniform float heat : hint_range(0.0, 1.0) = 0.0;
uniform float fps = 10.0;
uniform float seed = 0.0;
uniform bool frozen = false;
uniform float clock = -1.0;  // >= 0: use this instead of TIME (frame-exact recordings)
uniform vec4 col_face : source_color;
uniform vec4 col_mid : source_color;
uniform vec4 col_hot : source_color;
uniform vec4 col_line : source_color;

const float WIDE = 0.6;      // a tongue's half width, in cells
const float ALT = 0.6;       // small tongues' size next to big ones
const float LEAN = 0.6;      // how hard the field leans toward tongue centres

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// x: how close column x is to a tongue's centre (0..1, y: the same times that tongue's size).
vec2 tongues(float x, float t) {
	float i0 = floor(x / cell);
	vec2 best = vec2(0.0);
	for (int k = -1; k <= 1; k++) {
		float i = i0 + float(k);
		float r = hash(vec2(i + seed, 7.0));
		float cx = (i + 0.5) * cell + floor(sin(t * 2.5 + r * 6.283) + 0.5);
		float size = (mod(i, 2.0) < 0.5 ? 1.0 : ALT) * (0.5 + 0.5 * vnoise(vec2(i * 3.1 + seed, t * 2.0 + r * 10.0)));
		float near = max(0.0, 1.0 - abs(x + 0.5 - cx) / (cell * WIDE));
		best = max(best, vec2(near, size * near));
	}
	return best;
}

// Field strength at column x, h >= 1 rows above the box's top row; scrolling down the noise makes
// the tongues lick upward. `lean` = tongues(x).y. <= 0: no fire.
float field(float x, float h, float t, float lean) {
	float w = size_px.x;
	float edge = min(x, w - 1.0 - x);
	if (edge < chamfer + h) {
		return 0.0;
	}
	if (h <= shoulder) {
		return 1.0;
	}
	float n = vnoise(vec2(x * 0.38 + seed, h * 0.09 - t * 2.2)) * 0.6
		+ vnoise(vec2(x * 0.55 - seed, h * 0.20 - t * 3.4)) * 0.4;
	float fall = max(0.0, 1.0 - h / tip_max);
	float taper = min(1.0, (edge - chamfer - h + 1.0) / (w * 0.12));
	float gain = 4.2 + 0.8 * heat;
	float body = 0.85 + 0.15 * heat;
	float bias = (2.0 * lean - 1.0) * LEAN * fall;
	return (n - 0.3) * taper * gain * (0.1 + 0.9 * fall) + fall * body - 0.36 + bias;
}

// Rows of fire in column x: the highest burning row reached without two empty rows in a row,
// dipped between tongues (never below the shoulder). 0: none.
float column(float x, float t) {
	if (x < 0.0 || x > size_px.x - 1.0) {
		return 0.0;
	}
	vec2 tg = tongues(x, t);
	float top = 0.0;
	float gap = 0.0;
	for (int i = 1; i < int(fire_h) - 1; i++) {
		float h = float(i);
		if (field(x, h, t, tg.y) > 0.0) {
			top = h;
			gap = 0.0;
		} else {
			gap += 1.0;
			if (gap > 1.0) {
				break;
			}
		}
	}
	return max(min(top, 1.0), top - floor((1.0 - tg.x) * dip + 0.5));
}

// Column k's height with notches up to 2 px wide filled to the lower side (a..e = k-2 .. k+2).
float filled(float a, float b, float c, float d, float e) {
	return max(max(c, min(b, d)), max(min(b, e), min(a, d)));
}

void fragment() {
	vec2 px = floor(UV * size_px);
	float t = frozen ? seed : floor((clock >= 0.0 ? clock : TIME) * fps) / fps + seed;
	float x = px.x;
	float h = fire_h - px.y;
	// columns x-5 .. x+5 -> notches filled for x-3 .. x+3 -> clipped tops for x-2 .. x+2
	// (plain variables: some GL drivers reject arrays indexed by a loop counter)
	float c0 = column(x - 5.0, t);
	float c1 = column(x - 4.0, t);
	float c2 = column(x - 3.0, t);
	float c3 = column(x - 2.0, t);
	float c4 = column(x - 1.0, t);
	float c5 = column(x, t);
	float c6 = column(x + 1.0, t);
	float c7 = column(x + 2.0, t);
	float c8 = column(x + 3.0, t);
	float c9 = column(x + 4.0, t);
	float c10 = column(x + 5.0, t);
	float f0 = filled(c0, c1, c2, c3, c4);
	float f1 = filled(c1, c2, c3, c4, c5);
	float f2 = filled(c2, c3, c4, c5, c6);
	float f3 = filled(c3, c4, c5, c6, c7);
	float f4 = filled(c4, c5, c6, c7, c8);
	float f5 = filled(c5, c6, c7, c8, c9);
	float f6 = filled(c6, c7, c8, c9, c10);
	float top_l2 = min(f1, max(f0, f2) + spike);
	float top_l = min(f2, max(f1, f3) + spike);
	float top_c = min(f3, max(f2, f4) + spike);
	float top_r = min(f4, max(f3, f5) + spike);
	float top_r2 = min(f5, max(f4, f6) + spike);
	// outside the rect nothing burns
	float w = size_px.x;
	bool here = h == 0.0 ? min(x, w - 1.0 - x) >= chamfer : h >= 1.0 && h <= top_c;
	bool left = x >= 1.0 && (h == 0.0 ? min(x - 1.0, w - x) >= chamfer : h >= 1.0 && h <= top_l);
	bool right = x <= w - 2.0 && (h == 0.0 ? min(x + 1.0, w - 2.0 - x) >= chamfer : h >= 1.0 && h <= top_r);
	bool up = h + 1.0 <= top_c;
	bool down = h >= 1.0 && (h == 1.0 ? min(x, w - 1.0 - x) >= chamfer : h - 1.0 <= top_c);
	vec4 col = vec4(0.0);
	if (here) {
		col = col_face;
		float depth = top_c - h;
		float side = min(top_l, top_r) - h;
		if (h >= 1.0 && depth >= 1.0 && side >= 0.0) {
			col = col_mid;
			if (depth >= 1.0 + band && side >= 1.0 && min(top_l2, top_r2) >= h) {
				col = col_hot;
			}
		}
	} else if (left || right || up || down) {
		col = col_line;
	}
	COLOR = col;
}
