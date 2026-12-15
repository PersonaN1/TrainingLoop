// The app's own test links (tools/shipment_fixtures.py → Fixtures/shipments-v1.json): the shipment page must read
// every one of them like ShipmentCodec does. Run from the repository root: node --test site-tests/shipment.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { decodeShipment, shipmentFromJSON, ShipmentError } from "../site/s/shipment.js";

const fixtures = JSON.parse(readFileSync(new URL("../Packages/TrainingLoopCore/Tests/TrainingLoopCoreTests/Fixtures/shipments-v1.json", import.meta.url)));
const catalog = JSON.parse(readFileSync(new URL("../site/s/catalog.json", import.meta.url)));

test("fixtures are there", () => assert.ok(fixtures.length >= 12));

for (const fixture of fixtures) {
  test(fixture.name, async () => {
    if (fixture.error) {
      await assert.rejects(decodeShipment(fixture.payload, catalog.length),
        (e) => e instanceof ShipmentError && e.kind === fixture.error);
    } else {
      const shipment = await decodeShipment(fixture.payload, catalog.length);
      assert.deepEqual(shipment, shipmentFromJSON(fixture.json, catalog.length, fixture.version ?? 1));
    }
  });
}

test("full link reads as written", async () => {
  const full = fixtures.find((f) => f.name === "full");
  const s = await decodeShipment(full.payload, catalog.length);
  assert.equal(s.coachName, "Алексей Тренер");
  assert.equal(s.customExercises[0].measure, "repsAndTime");
  assert.equal(s.templates[0].items[2].superset.restWithinSeconds, 15);
  assert.deepEqual(s.templates[0].items[1].exercise.sets[1].right, { reps: 8, seconds: undefined, weightKg: 16 });
  assert.equal(s.sessions[1].name, "Бег 5 км");
});

test("catalog: number 1 is the back squat", () => {
  assert.equal(catalog[0].key, "barbell_back_squat");
  assert.equal(catalog.length, 126);
});
