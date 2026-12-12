// Shows a coach's shipment as text for a trainee without TrainingLoop (iPhone without the app, Android, desktop).
// Everything happens in the browser: the part after `#` never reaches a server.
import { decodeShipment, ShipmentError } from "./shipment.js";

const ru = (navigator.language || "ru").toLowerCase().startsWith("ru");
const t = ru ? {
  title: "Тренировка от тренера",
  titleMany: (n) => `${n} ${plural(n, "тренировка", "тренировки", "тренировок")} от тренера`,
  from: (name) => `Тренер: ${name}`,
  hint: "Откройте эту ссылку на iPhone с TrainingLoop — тренировки сами попадут в приложение.",
  store: "Скачать TrainingLoop в App Store",
  afterInstall: "После установки нажмите ссылку от тренера ещё раз.",
  sessions: "Расписание",
  superset: "Суперсет",
  rest: "отдых",
  restRound: "после круга",
  restWithin: "между упражнениями",
  kg: "кг", reps: "повт.", sec: "с", inTime: "за",
  left: "Л", right: "П", each: "на каждую сторону",
  errors: {
    notAShipment: "В ссылке нет тренировки. Попросите тренера прислать её заново.",
    damaged: "Ссылка повреждена — возможно, мессенджер обрезал длинное сообщение. Попросите тренера прислать её заново.",
    newerVersion: "Эта тренировка сделана в более новой версии. Обновите TrainingLoop или откройте ссылку в приложении.",
    tooLarge: "Ссылка слишком большая. Попросите тренера разделить тренировки на несколько ссылок.",
  },
} : {
  title: "Workout from your coach",
  titleMany: (n) => `${n} workouts from your coach`,
  from: (name) => `Coach: ${name}`,
  hint: "Open this link on an iPhone with TrainingLoop and the workouts go straight into the app.",
  store: "Get TrainingLoop on the App Store",
  afterInstall: "After installing, tap your coach's link again.",
  sessions: "Schedule",
  superset: "Superset",
  rest: "rest",
  restRound: "after a round",
  restWithin: "between exercises",
  kg: "kg", reps: "reps", sec: "s", inTime: "in",
  left: "L", right: "R", each: "each side",
  errors: {
    notAShipment: "There is no workout in this link. Ask your coach to send it again.",
    damaged: "The link is broken — a messenger may have cut a long message. Ask your coach to send it again.",
    newerVersion: "This workout was made in a newer version. Update TrainingLoop or open the link in the app.",
    tooLarge: "The link is too large. Ask your coach to split the workouts into several links.",
  },
};

function plural(n, one, few, many) {
  const d = n % 10, h = n % 100;
  if (d === 1 && h !== 11) return one;
  if (d >= 2 && d <= 4 && (h < 12 || h > 14)) return few;
  return many;
}

const $ = (id) => document.getElementById(id);
const el = (tag, text, cls) => {
  const node = document.createElement(tag);
  if (text !== undefined) node.textContent = text;
  if (cls) node.className = cls;
  return node;
};

function duration(seconds) {
  if (seconds < 60) return `${seconds} ${t.sec}`;
  return `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`;
}

const number = new Intl.NumberFormat(ru ? "ru" : "en", { maximumFractionDigits: 2 });

function side(values) {
  // "100 кг × 5", "12 повт.", "45 с", "20 повт. за 1:00", "16 кг × 20 за 1:00" (reps in a set time, D27)
  const weight = values.weightKg !== undefined ? `${number.format(values.weightKg)} ${t.kg}` : "";
  let text = values.reps === undefined ? weight : weight ? `${weight} × ${values.reps}` : `${values.reps} ${t.reps}`;
  if (values.seconds !== undefined) {
    text = values.reps !== undefined ? `${text} ${t.inTime} ${duration(values.seconds)}`
      : [weight, duration(values.seconds)].filter(Boolean).join(" · ");
  }
  return text || "—";
}

function setText(set) {
  if (set.right) return `${t.left} ${side(set)} · ${t.right} ${side(set.right)}`;
  return set.bothSides ? `${side(set)} ${t.each}` : side(set);
}

function exerciseBlock(exercise, shipment, catalog, label, showRest) {
  const li = el("li");
  const ref = exercise.ref;
  const name = "builtin" in ref
    ? (catalog[ref.builtin - 1]?.[ru ? "ru" : "en"] ?? `#${ref.builtin}`)
    : shipment.customExercises[ref.custom].name;
  li.append(el("div", label ? `${label}. ${name}` : name, "exercise"));
  const sets = el("ol", undefined, "sets");
  for (const set of exercise.sets) sets.append(el("li", setText(set)));
  li.append(sets);
  if (showRest && exercise.restSeconds > 0) li.append(el("div", `${t.rest} ${duration(exercise.restSeconds)}`, "muted"));
  if (exercise.note) li.append(el("div", exercise.note, "note"));
  return li;
}

function templateBlock(template, shipment, catalog) {
  const section = el("article", undefined, "template");
  section.append(el("h2", template.name));
  if (template.note) section.append(el("p", template.note, "note"));
  const list = el("ol", undefined, "items");
  for (const item of template.items) {
    if (item.exercise) {
      list.append(exerciseBlock(item.exercise, shipment, catalog, "", true));
    } else {
      const s = item.superset;
      const li = el("li", undefined, "superset");
      li.append(el("div", t.superset, "exercise"));
      const inner = el("ol", undefined, "items");
      s.exercises.forEach((e, i) => inner.append(exerciseBlock(e, shipment, catalog, String.fromCharCode(97 + i), false)));
      li.append(inner);
      li.append(el("div", `${t.rest}: ${duration(s.restWithinSeconds)} ${t.restWithin}, ${duration(s.restAfterSeconds)} ${t.restRound}`, "muted"));
      list.append(li);
    }
  }
  section.append(list);
  return section;
}

function sessionsBlock(shipment) {
  const names = new Map(shipment.templates.map((tpl) => [tpl.id, tpl.name]));
  const format = new Intl.DateTimeFormat(ru ? "ru" : "en", { weekday: "short", day: "numeric", month: "short", timeZone: "UTC" });
  const section = el("section");
  section.append(el("h2", t.sessions));
  const list = el("ul", undefined, "sessions");
  for (const s of [...shipment.sessions].sort((a, b) => a.day - b.day || (a.minuteOfDay ?? 0) - (b.minuteOfDay ?? 0))) {
    const date = new Date(Date.UTC(Math.floor(s.day / 10000), Math.floor(s.day / 100) % 100 - 1, s.day % 100));
    let when = format.format(date);
    if (s.minuteOfDay !== undefined) when += `, ${Math.floor(s.minuteOfDay / 60)}:${String(s.minuteOfDay % 60).padStart(2, "0")}`;
    list.append(el("li", `${when} — ${s.templateID ? names.get(s.templateID) : s.name}`));
  }
  section.append(list);
  return section;
}

function showError(kind) {
  $("error").textContent = t.errors[kind] ?? t.errors.damaged;
  $("error").hidden = false;
}

async function main() {
  document.documentElement.lang = ru ? "ru" : "en";
  $("title").textContent = t.title;
  $("hint").textContent = t.hint;
  $("store").textContent = t.store;
  $("after-install").textContent = t.afterInstall;
  // The banner's "Open" hands this very link to the app.
  document.querySelector('meta[name="apple-itunes-app"]')
    ?.setAttribute("content", `app-id=6837618686, app-argument=${location.href}`);

  let catalog = [];
  try {
    catalog = await (await fetch("catalog.json")).json();
  } catch {
    // Without the catalog built-in exercises show by number; the rest of the page still works.
  }
  let payload = location.hash.slice(1);
  try {
    payload = decodeURIComponent(payload);
  } catch {
    // A stray "%" isn't an escape: the payload check below calls it "not a shipment", as the app does.
  }
  let shipment;
  try {
    shipment = await decodeShipment(payload, catalog.length);
  } catch (error) {
    showError(error instanceof ShipmentError ? error.kind : "damaged");
    return;
  }
  const count = shipment.templates.length;
  if (count > 1) $("title").textContent = t.titleMany(count);
  document.title = `${$("title").textContent} — TrainingLoop`;
  $("from").textContent = t.from(shipment.coachName);
  if (shipment.comment) {
    $("comment").textContent = shipment.comment;
    $("comment").hidden = false;
  }
  if (shipment.sessions.length) {
    $("sessions").replaceWith(sessionsBlock(shipment));
  }
  for (const template of shipment.templates) $("templates").append(templateBlock(template, shipment, catalog));
}

// Another coach link opened in the same tab changes only the part after #.
addEventListener("hashchange", () => location.reload());
main();
