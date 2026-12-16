// Reads a coach's shipment link: the same format and checks as ShipmentCodec in TrainingLoopCore
// (docs/TECH.md T14). Tested on the app's own test links: site-tests/shipment.test.mjs.

/** The newest format this page reads. 1: whole IDs (22 characters); 2: coach's ID required, short IDs (8). */
export const VERSION = 2;
const MAX_JSON_BYTES = 256 * 1024;
const NAME_LIMIT = 60;
const TEXT_LIMIT = 1000;
const TEMPLATE_LIMIT = 100;

export class ShipmentError extends Error {
  /** @param {"notAShipment"|"damaged"|"newerVersion"|"tooLarge"} kind */
  constructor(kind) {
    super(kind);
    this.kind = kind;
  }
}

const fail = (kind) => { throw new ShipmentError(kind); };

/**
 * @param {string} payload the part after `#`
 * @param {number} catalogSize how many built-in exercise numbers this page knows
 */
export async function decodeShipment(payload, catalogSize) {
  if (!payload || !/^[A-Za-z0-9_-]+$/.test(payload)) fail("notAShipment");
  const bytes = base64url(payload);
  if (!bytes || bytes.length === 0) fail("damaged");
  if (bytes[0] > VERSION) fail("newerVersion");
  if (bytes[0] < 1) fail("damaged");
  const json = await inflate(bytes.subarray(1));
  let raw;
  try {
    raw = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(json));
  } catch {
    fail("damaged");
  }
  return check(read(raw, bytes[0]), catalogSize);
}

/** The checked shipment of already unpacked JSON (tests compare links with their expected JSON this way). */
export function shipmentFromJSON(raw, catalogSize, version = 1) {
  return check(read(raw, version), catalogSize);
}

function base64url(text) {
  if (text.length % 4 === 1) return null; // cut mid-character
  const base64 = text.replace(/-/g, "+").replace(/_/g, "/") + "=".repeat((4 - (text.length % 4)) % 4);
  try {
    return Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  } catch {
    return null;
  }
}

async function inflate(bytes) {
  if (bytes.length === 0) fail("damaged");
  const stream = new Blob([bytes]).stream().pipeThrough(new DecompressionStream("deflate-raw"));
  const reader = stream.getReader();
  const chunks = [];
  let size = 0;
  try {
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      size += value.length;
      if (size > MAX_JSON_BYTES) {
        reader.cancel().catch(() => {});
        fail("tooLarge");
      }
      chunks.push(value);
    }
  } catch (error) {
    if (error instanceof ShipmentError) throw error;
    fail("damaged");
  }
  const out = new Uint8Array(size);
  let at = 0;
  for (const chunk of chunks) {
    out.set(chunk, at);
    at += chunk.length;
  }
  return out;
}

// --- JSON with short keys → plain objects; unknown keys are skipped ---

const MEASURES = ["reps", "time", "repsAndTime"];
const isInt = Number.isInteger;
const str = (v) => (typeof v === "string" ? v : fail("damaged"));
const optStr = (v) => (v === undefined ? undefined : str(v));
const int = (v, fallback) => (v === undefined && fallback !== undefined ? fallback : isInt(v) ? v : fail("damaged"));
const optNum = (v) => (v === undefined ? undefined : typeof v === "number" ? v : fail("damaged"));
const arr = (v) => (v === undefined ? [] : Array.isArray(v) ? v : fail("damaged"));
const obj = (v) => (v && typeof v === "object" && !Array.isArray(v) ? v : fail("damaged"));
const ID = { 1: /^[A-Za-z0-9_-]{22}$/, 2: /^[A-Za-z0-9_-]{8}$/ };
let idPattern = ID[1];
// Template and session IDs only tie sessions to templates here, so the page keeps them as written.
const id = (v) => (typeof v === "string" && idPattern.test(v) ? v : fail("damaged"));
const cut = (s, limit) => (s === undefined ? undefined : [...s].slice(0, limit).join(""));
const nonEmpty = (s) => (s === "" ? undefined : s);

function read(raw, version) {
  obj(raw);
  idPattern = ID[version >= 2 ? 2 : 1];
  const coachId = typeof raw.ci === "string" && ID[1].test(raw.ci) ? raw.ci : undefined;
  if (version >= 2 && coachId === undefined) fail("damaged");
  return {
    coachName: str(raw.c),
    coachId,
    comment: nonEmpty(optStr(raw.k)),
    customExercises: arr(raw.x).map(readCustom),
    templates: arr(raw.t).map(readTemplate),
    sessions: arr(raw.s).map(readSession),
  };
}

function readCustom(raw) {
  obj(raw);
  if (!MEASURES.includes(str(raw.m))) fail("newerVersion");
  return {
    name: str(raw.n),
    measure: raw.m,
    weighted: raw.w === true,
    primaryGroup: typeof raw.g === "string" ? raw.g : "other",
    muscles: arr(raw.mu).filter((m) => typeof m === "string"),
    equipment: typeof raw.e === "string" ? raw.e : "other",
    bySide: raw.sd === true,
  };
}

function readTemplate(raw) {
  obj(raw);
  return { id: id(raw.id), name: str(raw.n), note: nonEmpty(optStr(raw.nt)), items: arr(raw.i).map(readItem) };
}

function readItem(raw) {
  obj(raw);
  if (raw.ss !== undefined) {
    return {
      superset: {
        exercises: arr(raw.ss).map(readExercise),
        restWithinSeconds: int(raw.ri, 0),
        restAfterSeconds: int(raw.ra, 0),
      },
    };
  }
  return { exercise: readExercise(raw) };
}

function readExercise(raw) {
  obj(raw);
  const builtin = raw.b, custom = raw.x;
  if ((builtin === undefined) === (custom === undefined)) fail("damaged");
  return {
    ref: builtin !== undefined ? { builtin: int(builtin) } : { custom: int(custom) },
    sets: arr(raw.st).map(readSet),
    restSeconds: int(raw.rs, 0),
    note: nonEmpty(optStr(raw.nt)),
  };
}

function readSet(raw) {
  obj(raw);
  const set = { reps: optNum(raw.r), seconds: optNum(raw.s), weightKg: optNum(raw.w), bothSides: raw["2"] === 1 };
  if (raw.R !== undefined) {
    const r = obj(raw.R);
    set.right = { reps: optNum(r.r), seconds: optNum(r.s), weightKg: optNum(r.w) };
    set.bothSides = true;
  }
  return set;
}

function readSession(raw) {
  obj(raw);
  return {
    id: id(raw.id),
    day: int(raw.d),
    minuteOfDay: raw.m === undefined ? undefined : int(raw.m),
    templateID: raw.t === undefined ? undefined : id(raw.t),
    name: nonEmpty(optStr(raw.n)),
  };
}

// --- The same checks as ShipmentCodec.checked ---

function check(shipment, catalogSize) {
  const { templates, sessions, customExercises } = shipment;
  if ((templates.length === 0 && sessions.length === 0) || templates.length > TEMPLATE_LIMIT) fail("damaged");
  const templateIDs = new Set(templates.map((t) => t.id));
  if (templateIDs.size !== templates.length) fail("damaged");
  for (const exercise of templates.flatMap(exercisesOf)) {
    if ("builtin" in exercise.ref) {
      const n = exercise.ref.builtin;
      if (n > catalogSize) fail("newerVersion");
      if (n < 1) fail("damaged");
    } else if (exercise.ref.custom < 0 || exercise.ref.custom >= customExercises.length) {
      fail("damaged");
    }
    if (exercise.restSeconds < 0) fail("damaged");
  }
  for (const session of sessions) {
    if (!validDay(session.day) || !(session.minuteOfDay === undefined || (session.minuteOfDay >= 0 && session.minuteOfDay < 1440))) {
      fail("damaged");
    }
    if (session.templateID !== undefined ? !templateIDs.has(session.templateID) : !session.name) fail("damaged");
  }

  shipment.coachName = cut(shipment.coachName, NAME_LIMIT);
  shipment.comment = cut(shipment.comment, TEXT_LIMIT);
  for (const exercise of customExercises) exercise.name = cut(exercise.name, NAME_LIMIT);
  for (const template of templates) {
    template.name = cut(template.name, NAME_LIMIT);
    template.note = cut(template.note, TEXT_LIMIT);
    for (const exercise of exercisesOf(template)) exercise.note = cut(exercise.note, TEXT_LIMIT);
  }
  for (const session of sessions) session.name = cut(session.name, NAME_LIMIT);
  return shipment;
}

export function exercisesOf(template) {
  return template.items.flatMap((item) => (item.superset ? item.superset.exercises : [item.exercise]));
}

function validDay(key) {
  const year = Math.floor(key / 10000), month = Math.floor(key / 100) % 100, day = key % 100;
  if (year < 2000 || year > 2100) return false;
  const date = new Date(Date.UTC(year, month - 1, day));
  return date.getUTCFullYear() === year && date.getUTCMonth() === month - 1 && date.getUTCDate() === day;
}
