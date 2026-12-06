// Scénario : quelques tirs du Siège (siege-trebuchet), capturés en vol et après impact.
//
//   node tools/capture.js siege-trebuchet/index.html tools/shots/siege.png \
//     --scenario tools/scenarios/siege-tirs.js
//
// SIEGE_LEVEL=N choisit le château (1 à 3, 0 pour le bac à sable). Chaque tir
// règle les curseurs comme le ferait un joueur, appuie sur TIRER, capture le
// projectile en vol puis l'état final, et affiche le texte « Pourquoi ? ».

const path = require("path");
const fs = require("fs");

const SHOTS = {
  1: [{ weight: 5, arm: 8, angle: 45 }, { weight: 2, arm: 6, angle: 45 }, { weight: 3, arm: 5, angle: 40 }, { weight: 3, arm: 5, angle: 30 }],
  2: [{ weight: 5, arm: 7, angle: 45 }, { weight: 6, arm: 7, angle: 45, ammo: "ball" }, { weight: 8, arm: 8, angle: 35, ammo: "barrel" }],
  3: [{ weight: 2, arm: 12, angle: 45 }, { weight: 10, arm: 12, angle: 45, ammo: "ball" }, { weight: 10, arm: 12, angle: 40, ammo: "ball" }],
  0: [{ weight: 5, arm: 8, angle: 45 }, { weight: 5, arm: 8, angle: 45, world: "moon" }],
};

module.exports = async function ({ page, out, step }) {
  const dir = path.dirname(out);
  const base = path.basename(out, ".png");
  fs.mkdirSync(dir, { recursive: true });
  const shot = (name) => page.screenshot({ path: path.join(dir, `${base}-${name}.png`) });

  const level = parseInt(process.env.SIEGE_LEVEL || "1", 10);
  await shot("0-menu");
  const cards = await page.$$(".level-card");
  await cards[level === 0 ? cards.length - 1 : level - 1].click();
  await step(2);
  await shot("1-depart");

  const setRange = (id, v) => page.$eval("#" + id, (el, v) => {
    el.value = v;
    el.dispatchEvent(new Event("input"));
  }, v);

  let n = 0;
  for (const s of SHOTS[level]) {
    n++;
    await setRange("weight", s.weight);
    await setRange("arm", s.arm);
    await setRange("angle", s.angle);
    await page.click(`#ammoList [data-ammo="${s.ammo || "stone"}"]`);
    if (s.world) await page.click(`#worldList [data-world="${s.world}"]`);
    await page.click("#fireBtn");

    // en vol : on capture au milieu de la trajectoire
    let f = 0;
    while (f < 2000 && (await page.evaluate(() => game.phase)) !== "flight") { await step(1); f++; }
    await step(60);
    await shot(`${n + 1}-tir${n}-vol`);
    while (f < 4000 && !["aim", "won"].includes(await page.evaluate(() => game.phase))) { await step(5); f += 5; }
    await step(80);
    await shot(`${n + 1}-tir${n}-fin`);
    const info = await page.evaluate(() => ({
      phase: game.phase,
      last: document.getElementById("lastShot").textContent,
      tip: document.getElementById("tipText").textContent,
      flags: document.getElementById("flagsLeft").textContent,
    }));
    console.log(`tir ${n} :`, JSON.stringify(info, null, 1));
  }
  console.log("captures écrites dans", dir);
};
