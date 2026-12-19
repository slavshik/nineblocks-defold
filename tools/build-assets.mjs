// Builds the Defold runtime assets from source/ (art and audio copied from nineblocks/demo/assets).
//
//   images: SVGs are rasterised at 2x their largest on-screen size; blocks, slots and
//           UI shapes are drawn here as SVG so every colour is a pre-baked sprite
//           (one sprite per cell keeps the board in a single batched draw call).
//   atlas:  assets/game.atlas lists every generated PNG.
//   audio:  the sound sprite source/sounds/track.mp3 is cut into one Ogg Vorbis file per sound;
//           the music is re-encoded to Ogg Vorbis (the stock engine has no Opus decoder).
//           Uses oggenc when it is installed, otherwise ffmpeg's built-in (stereo-only) encoder.
//   fonts:  source/fonts/*.ttf are copied to assets/fonts/.
//
// Run with `./build.sh assets` (needs node, ffmpeg and ImageMagick).

import {Resvg} from "@resvg/resvg-js";
import {execFileSync} from "node:child_process";
import {mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync} from "node:fs";
import {dirname, join, resolve} from "node:path";
import {fileURLToPath} from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SRC = join(ROOT, "source");
const OUT_IMG = join(ROOT, "assets/images");
const OUT_SND = join(ROOT, "assets/sounds");
const OUT_MUS = join(ROOT, "assets/music");
const R = 2; // texture scale relative to the 560x1000 logical layout

// ------------------------------------------------------------------ helpers
function fresh(dir, ext) {
    mkdirSync(dir, {recursive: true});
    for (const f of readdirSync(dir)) if (f.endsWith(ext)) rmSync(join(dir, f));
}

function png(name, svg, width) {
    const out = new Resvg(svg, {fitTo: {mode: "width", value: Math.round(width)}}).render().asPng();
    writeFileSync(join(OUT_IMG, name + ".png"), out);
}

const svg = (w, h, body) =>
    `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${body}</svg>`;
const rect = (x, y, w, h, r, fill, extra = "") =>
    `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${r}" fill="${fill}" ${extra}/>`;

// ------------------------------------------------------------------ palette (from demo/game.js)
const STYLE = {bg1: "#424c79", bg2: "#32385a"};
const COLORS = [
    {front: "#f555bb", bg: "#d42e98"},
    {front: "#ffa338", bg: "#e47a00"},
    {front: "#1d9ffe", bg: "#0067b2"},
    {front: "#fde23d", bg: "#c7a400"},
    {front: "#00cf48", bg: "#019233"},
    {front: "#a954f3", bg: "#812eca"},
    {front: "#db4850", bg: "#c02b33"},
    {front: "#17d5b9", bg: "#00927c"}
];
const SIZE = 54; // CellSprite.SIZE

// ------------------------------------------------------------------ images
function buildImages() {
    fresh(OUT_IMG, ".png");

    // SVG art from the game, at 2x its largest drawn size (see demo/game.js draw calls).
    const art = {
        "cup-gold": 44, // HUD 36, flyer 44
        "btn-bg": 84,
        "btn-bg-selected": 84,
        "powerup-ico-block": 88, // button 72, collect flyer 44 * 2
        "powerup-ico-bomb": 88,
        "powerup-ico-replace": 88,
        "field-block": 40,
        "field-bomb": 40,
        "field-replace": 40,
        bomb: 135, // drag icon 90 * 1.5
        bin: 97.6 * 0.81, // BIN_SCALE * 1.8 when open
        bin_cap: 112 * 0.81
    };
    for (const [name, size] of Object.entries(art)) {
        png(name.replace(/-/g, "_"), readFileSync(join(SRC, name + ".svg"), "utf8"), size * R);
    }

    // Blocks: front face over a darker base, 5px lower (drawCell).
    const S = SIZE * R;
    const block = c =>
        svg(S, S, rect(0, 5 * R, S, S - 5 * R, 8 * R, c.bg) + rect(0, 0, S, S - 5 * R, 8 * R, c.front));
    COLORS.forEach((c, i) => png(`cell_${i}`, block(c), S));
    png("cell_debris", block({front: STYLE.bg1, bg: STYLE.bg2}), S);

    // Board slot: white, tinted bg1 / bg2 at runtime.
    png("slot", svg(S, S, rect(0, 0, S, S, 4 * R, "#fff")), S);

    // Soft square used for the drag shadow (tinted black, alpha 0.3).
    const pad = 12 * R;
    const sw = S + pad * 2;
    png(
        "shadow",
        svg(
            sw,
            sw,
            `<filter id="b" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="${5 * R}"/></filter>` +
                rect(pad, pad, sw - pad * 2, sw - pad * 2, (55 / 3) * R, "#fff", 'filter="url(#b)"')
        ),
        sw
    );

    // Power-up counter badge (pill, slice-9 horizontally).
    png("badge", svg(30 * R, 30 * R, rect(1.5 * R, 1.5 * R, 27 * R, 27 * R, 13.5 * R, "#db4850", `stroke="#1d1f36" stroke-width="${3 * R}"`)), 30 * R);

    // Overlay button (slice-9): face with a darker bottom lip.
    const bw = 64 * R;
    const bh = 56 * R;
    png("button", svg(bw, bh, rect(0, 6 * R, bw, bh - 6 * R, 26 * R, "#0067b2") + rect(0, 0, bw, bh - 6 * R, 26 * R, "#1d9ffe")), bw);

    // Plain white square for overlays, confetti and flashes.
    png("white", svg(8, 8, rect(0, 0, 8, 8, 0, "#fff")), 8);

    // Placement contour (ShapeContourBlock / ShapeCountourCorner): every block is four
    // quadrants, each picking its shape by which neighbours are empty. One sprite per quadrant
    // type, drawn as the top-left quadrant of a FULL x FULL square centred on the block;
    // the game rotates it by 90° steps for the other three.
    {
        const F = SIZE + 1; // FULL
        const S2 = F / 2;
        const TH = S2 * 0.8;
        const rB = -TH * 0.7;
        const r1 = TH - TH * 0.7;
        const r2 = S2 - TH;
        const quads = {
            rounded: [`M0,0 L${-TH},0 L${-TH},${rB} A${r1},${r1} 0 0 1 ${rB},${-TH} L0,${-TH} Z`, `M${-TH},0 L${-TH},${rB} A${r1},${r1} 0 0 1 ${rB},${-TH} L0,${-TH}`],
            horizontal: [`M${-S2},${-TH} H0 V0 H${-S2} Z`, `M${-S2},${-TH} L0,${-TH}`],
            vertical: [`M${-TH},${-S2} H0 V0 H${-TH} Z`, `M${-TH},${-S2} L${-TH},0`],
            inverse: [`M0,0 L${-S2},0 L${-S2},${-TH} A${r2},${r2} 0 0 0 ${-TH},${-S2} L0,${-S2} Z`, `M${-S2},${-TH} A${r2},${r2} 0 0 0 ${-TH},${-S2}`],
            full: [`M${-S2},${-S2} H0 V0 H${-S2} Z`, null]
        };
        for (const [name, [fill, line]] of Object.entries(quads)) {
            const body =
                `<g transform="translate(${S2} ${S2})"><path d="${fill}" fill="rgb(37,47,105)" fill-opacity="0.72"/>` +
                (line ? `<path d="${line}" fill="none" stroke="#8195ff" stroke-width="3" stroke-linecap="round"/>` : "") +
                "</g>";
            png(`contour_${name}`, svg(F, F, body), F * R);
        }
    }

    // Round button face (mute), tinted at runtime, and the speaker icons from the demo page.
    png("circle", svg(46 * R, 46 * R, `<circle cx="${23 * R}" cy="${23 * R}" r="${23 * R}" fill="#fff"/>`), 46 * R);
    const icon = d => svg(24, 24, `<path fill="#fff" d="${d}"/>`);
    png("sound_on", icon("M3 9v6h4l5 5V4L7 9H3zm13.5 3A4.5 4.5 0 0 0 14 8v8a4.47 4.47 0 0 0 2.5-4zM14 3.23v2.06a7 7 0 0 1 0 13.42v2.06A9 9 0 0 0 14 3.23z"), 26 * R);
    png("sound_off", icon("M16.5 12A4.5 4.5 0 0 0 14 8v2.18l2.45 2.45c.03-.2.05-.41.05-.63zM19 12c0 .94-.2 1.82-.54 2.64l1.51 1.51A8.8 8.8 0 0 0 21 12a9 9 0 0 0-7-8.77v2.06A7 7 0 0 1 19 12zM4.27 3 3 4.27 7.73 9H3v6h4l5 5v-6.73l4.25 4.25c-.67.52-1.42.93-2.25 1.18v2.06a9 9 0 0 0 3.69-1.81L19.73 21 21 19.73l-9-9L4.27 3zM12 4 9.91 6.09 12 8.18V4z"), 26 * R);

    // Logo for the start screen (7.2em at 26px).
    execFileSync("magick", [join(SRC, "logo.jpg"), "-resize", `${Math.round(187 * R)}x`, "(", "+clone", "-alpha", "extract", "-draw", `fill black polygon 0,0 0,${36 * R} ${36 * R},0 fill white circle ${36 * R},${36 * R} ${36 * R},0`, "(", "+clone", "-flip", ")", "-compose", "Multiply", "-composite", "(", "+clone", "-flop", ")", "-compose", "Multiply", "-composite", ")", "-alpha", "off", "-compose", "CopyOpacity", "-composite", "-strip", join(OUT_IMG, "logo.png")]);

    // Soft blob from the 3D pack: shadows of lifted and flying blocks, drawn flat on the board.
    writeFileSync(join(OUT_IMG, "shadow_blob.png"), readFileSync(join(SRC, "3d/textures/shadow_blob.png")));

    // Atlas
    const names = readdirSync(OUT_IMG).filter(f => f.endsWith(".png")).sort();
    const atlas =
        names.map(f => `images {\n  image: "/assets/images/${f}"\n  sprite_trim_mode: SPRITE_TRIM_MODE_OFF\n}\n`).join("") +
        "margin: 2\nextrude_borders: 2\ninner_padding: 0\nmax_page_width: 0\nmax_page_height: 0\n";
    writeFileSync(join(ROOT, "assets/game.atlas"), atlas);
    console.log(`images: ${names.length} -> assets/game.atlas`);
}

// ------------------------------------------------------------------ audio
// [offset ms, duration ms] in source/sounds/track.mp3
const SPRITE = {
    bin_disposes_shape: [0, 1138],
    bin_open: [6000, 1232],
    bomb_click: [9000, 125],
    bomb_explosion: [11000, 2644],
    bonus_appeared: [15000, 1496],
    bonus_collected: [18000, 1826],
    combo_1: [21000, 2116],
    combo_2: [25000, 2067],
    combo_3: [29000, 2094],
    end_game: [33000, 6149],
    light_hint_shaking: [44000, 2768],
    light_tick: [48000, 188],
    magic_square: [50000, 961],
    no_moves_shaking: [52000, 1537],
    shape_breaks_1: [59000, 1805],
    shape_breaks_2: [62000, 1592],
    shape_breaks_3: [65000, 2028],
    shape_fly_back: [69000, 220],
    shape_place: [71000, 250],
    shuffle_shapes: [77000, 815]
};

function ffmpeg(args) {
    execFileSync("ffmpeg", ["-hide_banner", "-loglevel", "error", "-y", ...args]);
}

const hasOggenc = (() => {
    try {
        execFileSync("oggenc", ["--version"], {stdio: "ignore"});
        return true;
    } catch {
        return false;
    }
})();

/** Encodes a slice of `input` (whole file without `off`) to Ogg Vorbis at `out`. */
function vorbis(input, out, off, dur, quality) {
    const cut = off === undefined ? [] : ["-ss", off / 1000, "-t", dur / 1000];
    if (hasOggenc) {
        const wav = out.replace(/\.ogg$/, ".wav");
        ffmpeg([...cut, "-i", input, "-ar", "44100", wav].map(String));
        execFileSync("oggenc", ["-Q", "-q", String(quality), "-o", out, wav]);
        rmSync(wav);
    } else {
        ffmpeg([...cut, "-i", input, "-ac", "2", "-ar", "44100", "-c:a", "vorbis", "-strict", "-2", "-q:a", quality, out].map(String));
    }
}

function buildAudio() {
    for (const dir of [OUT_SND, OUT_MUS]) for (const ext of [".opus", ".ogg"]) fresh(dir, ext);
    const track = join(SRC, "sounds/track.mp3");
    for (const [name, [off, dur]] of Object.entries(SPRITE)) vorbis(track, join(OUT_SND, name + ".ogg"), off, dur, 4);
    vorbis(join(SRC, "music/relax.mp3"), join(OUT_MUS, "relax.ogg"), undefined, undefined, 3);

    // One game object holding a sound component per file: msg.post("/sounds#<name>", "play_sound").
    const component = (id, file, group, gain, looping) =>
        `embedded_components {\n  id: "${id}"\n  type: "sound"\n  data: "sound: \\"${file}\\"\\n` +
        `looping: ${looping}\\ngroup: \\"${group}\\"\\ngain: ${gain}\\npan: 0.0\\nspeed: 1.0\\n"\n}\n`;
    const go =
        Object.keys(SPRITE).map(n => component(n, `/assets/sounds/${n}.ogg`, "sfx", "1.0", 0)).join("") +
        component("music", "/assets/music/relax.ogg", "music", "0.35", 1);
    writeFileSync(join(ROOT, "assets/sounds.go"), go);
    console.log(`sounds: ${Object.keys(SPRITE).length} + music -> assets/sounds.go`);
}

function buildFonts() {
    const out = join(ROOT, "assets/fonts");
    fresh(out, ".ttf");
    for (const f of readdirSync(join(SRC, "fonts")).filter(f => f.endsWith(".ttf"))) {
        writeFileSync(join(out, f), readFileSync(join(SRC, "fonts", f)));
    }
    console.log("fonts -> assets/fonts");
}

// 3D pack (source/3d, made with Claude Design): models, textures, the block material and the
// motion / rigid-body modules, copied to assets/3d. The .model files name their mesh by file.
function build3d() {
    const out = join(ROOT, "assets/3d");
    rmSync(out, {recursive: true, force: true});
    const copy = (dir, keep) => {
        mkdirSync(join(out, dir), {recursive: true});
        for (const f of readdirSync(join(SRC, "3d", dir)).filter(keep)) {
            let data = readFileSync(join(SRC, "3d", dir, f));
            if (f.endsWith(".model")) data = data.toString().replace("{{NAME}}", f.replace(/\.model$/, ""));
            writeFileSync(join(out, dir, f), data);
        }
    };
    copy("models", f => f.endsWith(".glb"));
    copy("textures", f => f.endsWith(".png"));
    copy("defold", () => true);
    console.log("3d -> assets/3d");
}

const only = process.argv[2];
if (!only || only === "3d") build3d();
if (!only || only === "fonts") buildFonts();
if (!only || only === "images") buildImages();
if (!only || only === "audio") buildAudio();
