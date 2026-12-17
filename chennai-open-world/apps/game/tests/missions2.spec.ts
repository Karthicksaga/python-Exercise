/**
 * Stages 11 to 15, the street war, each played through with the test hooks (teleport to skip
 * the long drives across town, as `combat.spec.ts` does for stages 7 and 8).
 */
import { expect, test, type Page } from "@playwright/test";
import { GAME_WAIT, board, holdButton, probe, ready, snapshot, tapButton, teleport, waitGameTime } from "./support";

const FIRST_TEN = ["morning-walk", "borrowed-wheels", "auto-shift", "parcel-run", "cross-town", "bike-courier", "park-trouble", "bike-thieves", "godown-raid", "roundtana-showdown"];
const LATER = ["courier-chase", "tea-shop", "drive-by", "snake-pit", "turf-war"];

interface State {
  x: number;
  z: number;
  mode: string;
  money: number;
  health: number;
  mission: string | null;
  objective: string | null;
  target: { x: number; z: number } | null;
  quarry: { x: number; z: number } | null;
  weapons: string[];
  weapon: string;
  weaponAmmo: Record<string, number>;
  enemies: Array<{ x: number; z: number; health: number; group: string; weapon: string }>;
}
const state = async (page: Page) => (await snapshot(page)) as unknown as State;
type Hooks = { __cow: { giveWeapon(id: string, n: number): void; setHealth(h: number): void } };
const give = (page: Page, id: string, ammo: number) => page.evaluate(([w, n]) => (window as unknown as Hooks).__cow.giveWeapon(w!, Number(n)), [id, String(ammo)]);
/** Keep the player standing: these tests check that the stages can be finished, not how hard they are. */
const heal = (page: Page) => page.evaluate(() => (window as unknown as Hooks).__cow.setHealth(100));

/** Open the game with the stages before `id` complete. */
async function startAt(page: Page, id: string, money: number): Promise<void> {
  const done = [...FIRST_TEN, ...LATER.slice(0, LATER.indexOf(id))];
  await page.goto("/?quality=lite&start=play");
  await page.evaluate(([list, cash]) => {
    localStorage.clear();
    localStorage.setItem("cow-progress-v1", JSON.stringify({ completed: JSON.parse(list as string), money: cash }));
  }, [JSON.stringify(done), money] as const);
  await ready(page, true);
  expect((await state(page)).mission).toBe(id);
}

async function goToTarget(page: Page): Promise<void> {
  const s = await state(page);
  await teleport(page, s.target!.x, s.target!.z);
}

/** Beat the stage's group: stand 6 m from each enemy in turn, facing it, and hold FIRE. */
async function shootItOut(page: Page, objective: string, group: string, restart: string): Promise<void> {
  // When the enemy we shot at last round still has the same health, come at them from another
  // side next time (a CI run once spent 75 rounds firing from one spot without a hit).
  let last: { x: number; z: number; health: number } | null = null;
  let turn = 0;
  for (let round = 0; round < 80; round++) {
    const s = await state(page);
    if (s.objective === restart) {
      // Knocked out between heals (eight armed enemies hit hard) and sent back: return.
      await goToTarget(page);
      continue;
    }
    if (s.objective !== objective) break;
    await heal(page);
    // A teleport can land on a weapon lying in the street (stage 14's hideout has a shotgun with
    // eight shells on its street), and a new gun goes straight into the hand: once it is empty,
    // switch to a gun that still has rounds, as a player would (CI once fired an empty gun for 65 rounds).
    for (let k = 0; k < 6 && !((await state(page)).weaponAmmo[(await state(page)).weapon]! > 0); k++) await tapButton(page, "Switch weapon");
    const enemy = s.enemies.filter((e) => e.group === group && e.health > 0)[0];
    if (!enemy) {
      await waitGameTime(page, 0.3);
      continue;
    }
    // Stand 6 m off in a direction with nothing solid between (the ray starts clear of the
    // enemy's own collision box), trying the side the player is on first.
    if (last && Math.hypot(last.x - enemy.x, last.z - enemy.z) < 1.5 && last.health === enemy.health) turn++;
    last = { x: enemy.x, z: enemy.z, health: enemy.health };
    const toward = Math.atan2(s.x - enemy.x, s.z - enemy.z);
    let from = { x: enemy.x + Math.sin(toward) * 6, z: enemy.z + Math.cos(toward) * 6 };
    for (let j = 0; j < 8; j++) {
      const k = (j + turn) % 8;
      const a = toward + (k % 2 ? 1 : -1) * Math.ceil(k / 2) * (Math.PI / 4);
      const dx = Math.sin(a);
      const dz = Math.cos(a);
      const spot = { x: enemy.x + dx * 6, z: enemy.z + dz * 6 };
      const out = await probe(page, enemy.x + dx * 0.45, enemy.z + dz * 0.45, dx, dz, 5.55);
      const outClear = out === null || meetsSomeone(enemy.x + dx * (0.45 + out), enemy.z + dz * (0.45 + out));
      const back = outClear ? await probe(page, spot.x, spot.z, -dx, -dz, 6) : null;
      if (outClear && back !== null && meetsSomeone(enemy.x + dx * (6 - back), enemy.z + dz * (6 - back))) verified.push(spot);
      else if ((await probe(page, enemy.x + dx * 0.7, enemy.z + dz * 0.7, dx, dz, 6)) === null) open.push(spot);
    }
    const spots = [...verified, ...open];
    const from = spots.length > 0 ? spots[attempt % spots.length]! : { x: enemy.x + Math.sin(toward) * 6, z: enemy.z + Math.cos(toward) * 6 };
    await teleport(page, from.x, from.z, Math.atan2(-(enemy.x - from.x), -(enemy.z - from.z)));
    await heal(page);
    // Aim again at where the target is now: on a slow runner an enemy charging in can move off
    // the line while the teleport completes, and every shot then goes where it was (seen in CI
    // on stage 14: 65 rounds without a hit on a fists enemy).
    const now = (await state(page)).enemies.filter((e) => e.group === group && e.health > 0).sort((a, b) => Math.hypot(a.x - enemy.x, a.z - enemy.z) - Math.hypot(b.x - enemy.x, b.z - enemy.z))[0];
    if (now) await teleport(page, from.x, from.z, Math.atan2(-(now.x - from.x), -(now.z - from.z)));
    // A line per few rounds, so a failure shows how the fight went.
    if (round % 5 === 0) {
      const at = (p: { x: number; z: number }) => `${p.x.toFixed(1)},${p.z.toFixed(1)}`;
      console.log(`${group} round ${round}: health ${Math.round(s.health)}, standing ${s.enemies.filter((e) => e.group === group && e.health > 0).map((e) => `${e.weapon}:${e.health}`).join(" ")}; target ${enemy.weapon} at ${at(enemy)}, shooting from ${at(from)} (side ${turn % 8})`);
    }
    await holdButton(page, "Fire", 500);
  }
}

test("stage 11: catch the gang courier on Peters Road and take the money to the tea shop", async ({ page }) => {
  test.setTimeout(180_000);
  await startAt(page, "courier-chase", 10_000);
  expect((await state(page)).objective).toBe("Go to Peters Road, Royapettah");
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Get in a car");
  await board(page, "car-royapettah");
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Wait on Peters Road for the courier");
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Catch the courier: pull up beside him");
  // He rides off along the road.
  const first = (await state(page)).quarry!;
  await waitGameTime(page, 1.5);
  const moved = (await state(page)).quarry!;
  expect(Math.hypot(moved.x - first.x, moved.z - first.z)).toBeGreaterThan(5);
  // Draw up beside him.
  for (let i = 0; i < 20; i++) {
    const s = await state(page);
    if (!s.objective?.startsWith("Catch")) break;
    if (s.quarry) await teleport(page, s.quarry.x, s.quarry.z);
  }
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Take the money back to the tea shop, Triplicane High Road");
  expect((await state(page)).quarry).toBeNull();
  // The bag of money is in the car now; the tea shop's owner takes it at the kerb.
  expect(((await snapshot(page)) as unknown as { goods: { cargo: string[] } | null }).goods?.cargo).toEqual(["cash-bag"]);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).mission, { timeout: GAME_WAIT }).toBe("tea-shop");
  expect((await state(page)).money).toBe(10_000 + 2200);
});

test("stage 12: the racket comes to the tea shop and is beaten; the shotgun is the reward", async ({ page }) => {
  test.setTimeout(240_000);
  await startAt(page, "tea-shop", 12_200);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).enemies.filter((e) => e.group === "racket").length, { timeout: GAME_WAIT }).toBe(4);
  expect((await state(page)).objective).toBe("Send the racket packing");
  await give(page, "pistol", 80);
  await shootItOut(page, "Send the racket packing", "racket", "Wait at the tea shop");
  await expect.poll(async () => (await state(page)).mission, { timeout: GAME_WAIT }).toBe("drive-by");
  const end = await state(page);
  expect(end.money).toBe(12_200 + 2500);
  expect(end.weapons).toContain("shotgun");
  // Given, not put in the hand, so none has been fired yet.
  expect(end.weaponAmmo.shotgun).toBe(14);
  await expect(page.getByRole("status")).toContainText("Stage 12 complete");
});

test("stage 13: get on the bike with the crew shooting, and ride out to the beach road", async ({ page }) => {
  test.setTimeout(180_000);
  await startAt(page, "drive-by", 14_700);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Get on the motorbike");
  await board(page, "bike-triplicane");
  await expect.poll(async () => (await state(page)).objective, { timeout: GAME_WAIT }).toBe("Ride to the beach road before they get you");
  // The ambush appears as you ride off: armed, in the gang's colours.
  await expect.poll(async () => (await state(page)).enemies.filter((e) => e.group === "driveby").length, { timeout: GAME_WAIT }).toBe(4);
  expect((await state(page)).enemies.some((e) => e.weapon === "smg")).toBe(true);
  await heal(page);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).mission, { timeout: GAME_WAIT }).toBe("snake-pit");
  const end = await state(page);
  expect(end.money).toBe(14_700 + 2000);
  expect(end.weapons).toContain("smg");
  expect(end.enemies.filter((e) => e.group === "driveby")).toHaveLength(0); // the ambush is gone
});

test("stage 14: clear out the hideout with the SMG", async ({ page }) => {
  test.setTimeout(300_000);
  await startAt(page, "snake-pit", 16_700);
  await give(page, "smg", 360);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).enemies.filter((e) => e.group === "hideout").length, { timeout: GAME_WAIT }).toBe(6);
  const before = (await state(page)).weaponAmmo.smg!;
  await shootItOut(page, "Clear out the hideout", "hideout", "Find the hideout, Egmore");
  await expect.poll(async () => (await state(page)).mission, { timeout: GAME_WAIT }).toBe("turf-war");
  const end = await state(page);
  expect(end.money).toBe(16_700 + 3500);
  expect(before - (end.weaponAmmo.smg ?? 0)).toBeGreaterThan(10);
});

test("stage 15: win the turf war at the clock tower, and the street war is over (stage 16 is next)", async ({ page }) => {
  test.setTimeout(300_000);
  await startAt(page, "turf-war", 20_200);
  await give(page, "shotgun", 40);
  await give(page, "smg", 360);
  await goToTarget(page);
  await expect.poll(async () => (await state(page)).enemies.filter((e) => e.group === "turf").length, { timeout: GAME_WAIT }).toBe(8);
  await shootItOut(page, "Win the turf war", "turf", "Go to the clock tower, Royapettah");
  await expect.poll(async () => (await state(page)).mission, { timeout: GAME_WAIT }).toBe("wedding-party"); // stage 16 (laterStages.ts) now follows the street war
  expect((await state(page)).money).toBe(20_200 + 6000);
});
