// Capture Hell's Survivant 2 (Godot/wasm) en cours de partie.
//
//   node tools/capture.js http://localhost:8124/index.html sortie.png \
//     --scenario tools/scenarios/hs2-gameplay.js --no-step
//
// Aucune coordonnée de clic : l'écran-titre se pilote au clavier comme la v1
// (Z/S pour l'élément, Entrée pour combattre). HS2_ELEMENT_STEPS avance d'autant
// d'éléments depuis « Sang » (1 = Violence, 3 = Feu, 5 = Ombre…). HS2_CLASS=1|2|3
// ouvre l'écran des classes et y choisit la classe (si elle est débloquée : sur
// une sauvegarde neuve, seul le Survivant l'est). Le menu est aussi capturé dans
// <sortie>-menu.png.

const BOOT_MS = 15000;
const PLAY_MS = parseInt(process.env.HS2_PLAY_MS || "9000", 10);

const sleep = ms => new Promise(r => setTimeout(r, ms));

module.exports = async ({ page, out }) => {
  await sleep(BOOT_MS);
  // Focus du canevas : coin vide, hors du panneau du menu (pas un bouton).
  await page.mouse.click(12, 300);
  const steps = parseInt(process.env.HS2_ELEMENT_STEPS || "0", 10);
  for (let i = 0; i < steps; i++) {
    await page.keyboard.press("KeyS");
    await sleep(150);
  }
  // Écran des classes : C l'ouvre, 1/2/3 choisissent une classe débloquée
  // (jamais d'achat au clavier), Échap le referme. Capturé dans <sortie>-classes.png.
  const cls = process.env.HS2_CLASS;
  if (cls) {
    await page.keyboard.press("KeyC");
    await sleep(400);
    await page.keyboard.press(`Digit${cls}`);
    await sleep(300);
    await page.screenshot({ path: out.replace(/\.png$/, "-classes.png") });
    await page.keyboard.press("Escape");
  }
  await sleep(300);
  await page.screenshot({ path: out.replace(/\.png$/, "-menu.png") });
  await page.keyboard.press("Enter");
  await sleep(2500);

  // Le héros tourne en rond en frappant, pour que les vagues l'atteignent.
  const keys = ["KeyD", "KeyS", "KeyQ", "KeyZ"];
  const end = Date.now() + PLAY_MS;
  let k = 0;
  while (Date.now() < end) {
    await page.keyboard.down(keys[k % 4]);
    for (let i = 0; i < 4; i++) {
      await page.keyboard.press("Space");
      await sleep(150);
    }
    await page.keyboard.up(keys[k % 4]);
    k++;
  }
  await page.keyboard.press("Space");
  await sleep(120);
  await page.screenshot({ path: out });
  console.log("capture :", out);
};
