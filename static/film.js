// Film mode: the whole story is video. Two <video> layers crossfade, *_idle clips loop seamlessly,
// one-shot clips (briefing, battle, boss, ...) play through and hold their last frame until the next scene.
export const FILM_CLIPS = ['hall_idle', 'brief', 'march', 'forest_idle', 'battle', 'boss', 'return', 'victory',
  'defeat', 'infirmary_idle', 'heal', 'telepathy', 'telepathy_idle'];

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export function createFilm() {
  const layers = ['vA', 'vB'].map((id) => document.getElementById(id));
  let front = 0, looping = null;

  async function cue(name, loop) {
    const back = layers[1 - front], old = layers[front];
    back.loop = loop; back.src = `/static/art/clips/${name}.mp4`;
    await new Promise((r) => { back.oncanplay = r; back.onerror = r; setTimeout(r, 6000); });
    back.currentTime = 0; await back.play().catch(() => {});
    back.classList.add('show'); old.classList.remove('show');
    setTimeout(() => { if (!old.classList.contains('show')) old.pause(); }, 800);
    front = 1 - front;
    return back;
  }
  return {
    async loop(name) { if (looping === name) return; looping = name; await cue(name, true); },
    async play(name) {
      looping = null;
      const v = await cue(name, false);
      await new Promise((r) => { v.onended = r; setTimeout(r, ((v.duration || 6) + 1) * 1000); });
    },
    get scene() { return looping; },
  };
}
