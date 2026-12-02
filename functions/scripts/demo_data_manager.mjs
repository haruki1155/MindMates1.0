#!/usr/bin/env node
/**
 * MindMate Staging Database Backup, Clean Reset & Heavy-Load Demo Simulation CLI
 *
 * Strictly staging/dev only — Production (`mind-mates-cd2cf`) is hardcoded as forbidden.
 * Uses local Application Default Credentials (gcloud ADC); never stores secrets.
 *
 * Commands:
 *   node scripts/demo_data_manager.mjs status [--project mindmate-staging]
 *   node scripts/demo_data_manager.mjs backup [--project mindmate-staging]
 *   node scripts/demo_data_manager.mjs reset [--project mindmate-staging] [--dry-run] [--skip-backup]
 *   node scripts/demo_data_manager.mjs seed-heavy [--project mindmate-staging] [--dry-run] [--seed 20261201]
 *   node scripts/demo_data_manager.mjs clear-heavy [--project mindmate-staging] [--dry-run]
 */

import fs from "node:fs";
import path from "node:path";
import {createHash, randomUUID} from "node:crypto";
import {fileURLToPath} from "node:url";
import {createRequire} from "node:module";

import {initializeApp} from "firebase-admin/app";
import {getAuth} from "firebase-admin/auth";
import {GeoPoint, getFirestore, Timestamp} from "firebase-admin/firestore";
import {getStorage} from "firebase-admin/storage";

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);
const functionsDir = path.resolve(__dirname, "..");
const repoRoot = path.resolve(functionsDir, "..");
const require = createRequire(import.meta.url);

// Compiled TypeScript modules (run `npm run build` first; npm demo:* scripts run it automatically).
const policy = require(path.join(functionsDir, "lib", "demo_data_policy.js"));
const assessmentCatalog = require(path.join(functionsDir, "lib", "assessment", "catalog.js"));
const assessmentCalc = require(path.join(functionsDir, "lib", "assessment", "calculator.js"));
const studentV4Catalog = require(path.join(functionsDir, "lib", "assessment", "student_v4_catalog.js"));
const studentV4Calc = require(path.join(functionsDir, "lib", "assessment", "student_v4_calculator.js"));
const workplaceV4Catalog = require(path.join(functionsDir, "lib", "assessment", "workplace_v4_catalog.js"));
const workplaceV4Calc = require(path.join(functionsDir, "lib", "assessment", "workplace_v4_calculator.js"));

const {
  allocateDemoUpcomingSlots,
  assertAllowedDemoProject,
  classifyCollection,
  DEMO_SEED_PREFIX,
  isDemoSeedRecord,
  isPreservedPortalUser,
  shouldDeleteStoragePath,
} = policy;

const MANILA_OFFSET_MS = 8 * 60 * 60 * 1000;
const DAY_MS = 24 * 60 * 60 * 1000;

function parseArgs(argv) {
  const args = argv.slice(2);
  const command = args[0] || "status";
  let projectId = "mindmate-staging";
  let dryRun = false;
  let skipBackup = false;
  let seed = 20261201;

  for (let i = 1; i < args.length; i++) {
    const token = args[i];
    if (token === "--dry-run") dryRun = true;
    else if (token === "--skip-backup") skipBackup = true;
    else if (token === "--project" && args[i + 1]) {
      projectId = args[++i];
    } else if (token.startsWith("--project=")) {
      projectId = token.slice("--project=".length);
    } else if (token === "--seed" && args[i + 1]) {
      seed = Number(args[++i]) || seed;
    } else if (token.startsWith("--seed=")) {
      seed = Number(token.slice("--seed=".length)) || seed;
    } else {
      throw new Error(`Unknown argument: ${token}`);
    }
  }
  return {command, projectId: assertAllowedDemoProject(projectId), dryRun, skipBackup, seed};
}

function mulberry32(seed) {
  let state = seed >>> 0;
  return () => {
    state |= 0;
    state = (state + 0x6D2B79F5) | 0;
    let t = Math.imul(state ^ (state >>> 15), 1 | state);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function pick(rng, list) {
  return list[Math.floor(rng() * list.length)];
}

function pickWeighted(rng, entries) {
  const total = entries.reduce((sum, item) => sum + item.weight, 0);
  let r = rng() * total;
  for (const item of entries) {
    r -= item.weight;
    if (r <= 0) return item.value;
  }
  return entries[entries.length - 1].value;
}

function manilaDateKey(date) {
  const shifted = new Date(date.getTime() + MANILA_OFFSET_MS);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, "0");
  const d = String(shifted.getUTCDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function compactDateKey(isoDate) {
  return isoDate.replace(/-/g, "");
}

function manilaDayOfWeek(isoDate) {
  // 0 = Sun, 1 = Mon ... 6 = Sat
  return new Date(`${isoDate}T12:00:00+08:00`).getUTCDay();
}

function manilaTimestamp(isoDate, hour, minute = 0) {
  const hh = String(hour).padStart(2, "0");
  const mm = String(minute).padStart(2, "0");
  return Timestamp.fromDate(new Date(`${isoDate}T${hh}:${mm}:00+08:00`));
}

function isoDateOffset(anchorDate, deltaDays) {
  const shifted = new Date(anchorDate.getTime() + MANILA_OFFSET_MS + deltaDays * DAY_MS);
  const y = shifted.getUTCFullYear();
  const m = String(shifted.getUTCMonth() + 1).padStart(2, "0");
  const d = String(shifted.getUTCDate()).padStart(2, "0");
  return `${y}-${m}-${d}`;
}

function serializeValue(value) {
  if (value == null) return value;
  if (value instanceof Timestamp) {
    return {__type: "Timestamp", seconds: value.seconds, nanoseconds: value.nanoseconds, iso: value.toDate().toISOString()};
  }
  if (value instanceof Date) {
    return {__type: "Date", iso: value.toISOString()};
  }
  if (value instanceof GeoPoint) {
    return {__type: "GeoPoint", latitude: value.latitude, longitude: value.longitude};
  }
  if (typeof value === "object" && typeof value.path === "string" && typeof value.id === "string" && typeof value.firestore === "object") {
    return {__type: "DocumentReference", path: value.path};
  }
  if (Array.isArray(value)) return value.map(serializeValue);
  if (typeof value === "object") {
    const out = {};
    for (const [k, v] of Object.entries(value)) out[k] = serializeValue(v);
    return out;
  }
  return value;
}

async function resolvePreservedPortalContext(db) {
  const secSnap = await db.doc("system_config/security").get();
  const superAdminUid = secSnap.exists ? String(secSnap.data()?.superAdminUid ?? "").trim() : "";
  const usersSnap = await db.collection("users").get();

  const preservedPortalUsers = [];
  const appUsers = [];
  const demoUsers = [];

  for (const doc of usersSnap.docs) {
    const data = doc.data() ?? {};
    if (isPreservedPortalUser(doc.id, data, superAdminUid)) {
      preservedPortalUsers.push({
        uid: doc.id,
        role: String(data.accessRole ?? data.role ?? "admin"),
        staffAccountStatus: data.staffAccountStatus ?? null,
        email: String(data.email ?? ""),
        name: String(data.name ?? ""),
        assignedCollegeIds: Array.isArray(data.assignedCollegeIds) ? data.assignedCollegeIds : [],
      });
    } else {
      appUsers.push({uid: doc.id, email: String(data.email ?? ""), demoSeed: isDemoSeedRecord(doc.id, data)});
      if (isDemoSeedRecord(doc.id, data)) demoUsers.push(doc.id);
    }
  }

  const preservedPortalUids = new Set(preservedPortalUsers.map((u) => u.uid));
  if (superAdminUid) preservedPortalUids.add(superAdminUid);

  return {superAdminUid, preservedPortalUsers, preservedPortalUids, appUsers, demoUsers};
}

async function listAllAuthUsers(auth) {
  const all = [];
  let pageToken;
  do {
    const page = await auth.listUsers(1000, pageToken);
    all.push(...page.users);
    pageToken = page.pageToken;
  } while (pageToken);
  return all;
}

async function listStorageFilesSafe(storage, projectId) {
  const bucketNames = [`${projectId}.firebasestorage.app`, `${projectId}.appspot.com`];
  for (const bucketName of bucketNames) {
    try {
      const bucket = storage.bucket(bucketName);
      const [exists] = await bucket.exists();
      if (!exists) continue;
      const [files] = await bucket.getFiles();
      return {bucket, bucketName, files};
    } catch {
      // Try next candidate bucket name.
    }
  }
  return {bucket: null, bucketName: null, files: []};
}

class BatchWriter {
  constructor(db, {dryRun = false, batchSize = 400} = {}) {
    this.db = db;
    this.dryRun = dryRun;
    this.batchSize = batchSize;
    this.batch = dryRun ? null : db.batch();
    this.pending = 0;
    this.totalWrites = 0;
    this.countsByCollection = new Map();
  }

  _track(ref) {
    const rootCol = ref.path.split("/")[0];
    this.countsByCollection.set(rootCol, (this.countsByCollection.get(rootCol) ?? 0) + 1);
    this.totalWrites++;
  }

  async set(ref, data, options) {
    this._track(ref);
    if (this.dryRun) return;
    if (options) this.batch.set(ref, data, options);
    else this.batch.set(ref, data);
    this.pending++;
    if (this.pending >= this.batchSize) await this.flush();
  }

  async flush() {
    if (this.dryRun || this.pending === 0) return;
    await this.batch.commit();
    this.batch = this.db.batch();
    this.pending = 0;
  }
}

async function cmdStatus(db, auth, storage, projectId) {
  const cols = (await db.listCollections()).sort((a, b) => a.id.localeCompare(b.id));
  const ctx = await resolvePreservedPortalContext(db);
  const authUsers = await listAllAuthUsers(auth);
  const preservedAuth = authUsers.filter((u) => ctx.preservedPortalUids.has(u.uid));
  const nonPortalAuth = authUsers.filter((u) => !ctx.preservedPortalUids.has(u.uid));
  const storageInfo = await listStorageFilesSafe(storage, projectId);
  const deletableStorage = storageInfo.files.filter((f) => shouldDeleteStoragePath(f.name, ctx.preservedPortalUids));

  console.log(`\n=== MindMate Staging Status (${projectId}) ===`);
  console.log(`Super Admin UID : ${ctx.superAdminUid || "(not set)"}`);
  console.log(`Portal Accounts : ${ctx.preservedPortalUsers.length} (PRESERVED)`);
  for (const p of ctx.preservedPortalUsers) {
    console.log(`  - ${p.uid} | ${p.role.padEnd(11)} | ${p.email} (${p.name})`);
  }
  console.log(`App Users       : ${ctx.appUsers.length} (${ctx.demoUsers.length} demo-seeded)`);
  console.log(`Firebase Auth   : ${authUsers.length} total (${preservedAuth.length} portal preserved, ${nonPortalAuth.length} non-portal)`);
  console.log(`Storage Bucket  : ${storageInfo.bucketName ?? "(none)"} (${storageInfo.files.length} total files, ${deletableStorage.length} app files)`);

  console.log(`\nTop-Level Collections (${cols.length}):`);
  for (const col of cols) {
    const action = classifyCollection(col.id);
    const count = (await col.count().get()).data().count;
    console.log(`  [${action.padEnd(9)}] ${col.id.padEnd(38)} ${count}`);
  }
}

async function mapWithConcurrency(items, concurrency, fn) {
  const results = new Array(items.length);
  let nextIdx = 0;
  const workerCount = Math.min(Math.max(1, concurrency), items.length);
  const workers = Array.from({length: workerCount}, async () => {
    while (true) {
      const idx = nextIdx++;
      if (idx >= items.length) return;
      results[idx] = await fn(items[idx], idx);
    }
  });
  await Promise.all(workers);
  return results;
}

async function exportCollection(colRef, concurrency = 40) {
  const [snap, allRefs] = await Promise.all([colRef.get(), colRef.listDocuments()]);
  const snapById = new Map();
  for (const doc of snap.docs) snapById.set(doc.id, doc);

  // Merge doc refs so both normal docs and phantom parents (subcollections only) are preserved.
  const refById = new Map();
  for (const doc of snap.docs) refById.set(doc.id, doc.ref);
  for (const ref of allRefs) {
    if (!refById.has(ref.id)) refById.set(ref.id, ref);
  }
  const orderedRefs = [...refById.values()].sort((a, b) => a.id.localeCompare(b.id));

  return mapWithConcurrency(orderedRefs, concurrency, async (ref) => {
    const docSnap = snapById.get(ref.id);
    const subcols = await ref.listCollections();
    const subcollections = {};
    for (const sub of subcols) {
      subcollections[sub.id] = await exportCollection(sub, concurrency);
    }
    return {
      id: ref.id,
      exists: Boolean(docSnap?.exists),
      data: docSnap?.exists ? serializeValue(docSnap.data()) : null,
      ...(Object.keys(subcollections).length ? {subcollections} : {}),
    };
  });
}

async function cmdBackup(db, auth, projectId) {
  const stamp = new Date().toISOString().replace(/[:.]/g, "-").replace("T", "_").slice(0, 19);
  const backupDir = path.join(repoRoot, ".backups", `${projectId}-${stamp}`);
  const firestoreDir = path.join(backupDir, "firestore");
  fs.mkdirSync(firestoreDir, {recursive: true});

  const cols = (await db.listCollections()).sort((a, b) => a.id.localeCompare(b.id));
  const summary = {};
  let totalDocs = 0;

  for (let i = 0; i < cols.length; i++) {
    const col = cols[i];
    const docs = await exportCollection(col, 40);
    fs.writeFileSync(path.join(firestoreDir, `${col.id}.json`), JSON.stringify(docs, null, 2));
    summary[col.id] = docs.length;
    totalDocs += docs.length;
    if (docs.length > 0) {
      console.log(`  [backup ${i + 1}/${cols.length}] ${col.id}: ${docs.length} docs`);
    }
  }

  const authUsers = await listAllAuthUsers(auth);
  const authSummary = authUsers.map((u) => ({
    uid: u.uid,
    email: u.email ?? null,
    displayName: u.displayName ?? null,
    emailVerified: u.emailVerified,
    disabled: u.disabled,
    customClaims: u.customClaims ?? null,
    creationTime: u.metadata.creationTime,
    lastSignInTime: u.metadata.lastSignInTime,
  }));
  fs.writeFileSync(path.join(backupDir, "auth_users.json"), JSON.stringify(authSummary, null, 2));

  const manifest = {
    projectId,
    createdAt: new Date().toISOString(),
    collectionCount: cols.length,
    totalTopLevelDocs: totalDocs,
    authUserCount: authSummary.length,
    collections: summary,
  };
  fs.writeFileSync(path.join(backupDir, "manifest.json"), JSON.stringify(manifest, null, 2));

  console.log(`Backup written to: ${backupDir}`);
  console.log(`  Collections: ${cols.length}, Top-level docs/parents: ${totalDocs}, Auth users: ${authSummary.length}`);
  return backupDir;
}

async function cmdReset(db, auth, storage, projectId, {dryRun, skipBackup}) {
  const ctx = await resolvePreservedPortalContext(db);
  if (ctx.preservedPortalUids.size === 0) {
    throw new Error("SAFETY ABORT: Zero portal/admin accounts found. Refusing to reset.");
  }

  console.log(`\n=== MindMate Staging Clean Reset (${projectId})${dryRun ? " [DRY RUN]" : ""} ===`);
  console.log(`Preserving ${ctx.preservedPortalUsers.length} Admin Web Portal accounts:`);
  for (const p of ctx.preservedPortalUsers) {
    console.log(`  KEEP: ${p.uid} (${p.role}) ${p.email}`);
  }

  if (!dryRun && !skipBackup) {
    console.log("\nStep 1: Creating pre-reset local safety backup...");
    await cmdBackup(db, auth, projectId);
  } else if (dryRun) {
    console.log("\nStep 1: [DRY RUN] Skipping backup write.");
  } else {
    console.log("\nStep 1: --skip-backup passed; proceeding without new backup.");
  }

  const cols = (await db.listCollections()).sort((a, b) => a.id.localeCompare(b.id));
  const preserved = [];
  const wiped = [];
  const unknown = [];

  console.log("\nStep 2: Processing Firestore collections...");
  for (const col of cols) {
    const action = classifyCollection(col.id);
    if (action === "preserve") {
      const count = (await col.count().get()).data().count;
      preserved.push(`${col.id} (${count})`);
      continue;
    }
    if (action === "unknown") {
      unknown.push(col.id);
      console.warn(`  [WARN] Skipping unrecognized collection: ${col.id}`);
      continue;
    }
    if (action === "wipe") {
      const refs = await col.listDocuments();
      wiped.push({name: col.id, docs: refs.length});
      if (!dryRun && refs.length > 0) {
        await db.recursiveDelete(col);
      }
      console.log(`  [${dryRun ? "WOULD WIPE" : "WIPED"}] ${col.id} (${refs.length} top-level refs + subcollections)`);
      continue;
    }
    if (action === "selective") {
      if (col.id === "users") {
        const snap = await col.get();
        const toDelete = snap.docs.filter((doc) => !ctx.preservedPortalUids.has(doc.id));
        if (!dryRun && toDelete.length > 0) {
          await mapWithConcurrency(toDelete, 16, (doc) => db.recursiveDelete(doc.ref));
        }
        console.log(`  [${dryRun ? "WOULD PRUNE" : "PRUNED"}] users: deleted ${toDelete.length} app users, kept ${snap.size - toDelete.length} portal users`);
      } else if (col.id === "user_devices") {
        const refs = await col.listDocuments();
        const toDelete = refs.filter((ref) => !ctx.preservedPortalUids.has(ref.id));
        if (!dryRun && toDelete.length > 0) {
          await mapWithConcurrency(toDelete, 16, (ref) => db.recursiveDelete(ref));
        }
        console.log(`  [${dryRun ? "WOULD PRUNE" : "PRUNED"}] user_devices: deleted ${toDelete.length} non-portal device trees, kept ${refs.length - toDelete.length}`);
      } else if (col.id === "employee_id_reservations") {
        const snap = await col.get();
        const toDelete = snap.docs.filter((doc) => {
          const ownerUid = String(doc.data()?.userId ?? "").trim();
          return !(ownerUid && ctx.preservedPortalUids.has(ownerUid));
        });
        if (!dryRun && toDelete.length > 0) {
          await mapWithConcurrency(toDelete, 16, (doc) => doc.ref.delete());
        }
        console.log(`  [${dryRun ? "WOULD PRUNE" : "PRUNED"}] employee_id_reservations: deleted ${toDelete.length} stale rows, kept ${snap.size - toDelete.length}`);
      } else if (col.id === "staffAccessRequests") {
        const snap = await col.get();
        const toDelete = snap.docs.filter((doc) => {
          const applicantUid = String(doc.data()?.applicantUserId ?? "").trim();
          return !(applicantUid && ctx.preservedPortalUids.has(applicantUid));
        });
        if (!dryRun && toDelete.length > 0) {
          await mapWithConcurrency(toDelete, 16, (doc) => doc.ref.delete());
        }
        console.log(`  [${dryRun ? "WOULD PRUNE" : "PRUNED"}] staffAccessRequests: deleted ${toDelete.length} non-preserved rows, kept ${snap.size - toDelete.length}`);
      }
    }
  }

  console.log(`\nPreserved collections (${preserved.length}): ${preserved.join(", ")}`);
  if (unknown.length) console.log(`Skipped unknown collections (${unknown.length}): ${unknown.join(", ")}`);

  if (!dryRun) {
    // Allow asynchronous onDocumentDeleted/onDocumentWritten triggers (e.g. secret_chat/mind_aid rollups)
    // to settle, then sweep any residual wipe-tier collections they wrote back.
    await new Promise((resolve) => setTimeout(resolve, 2500));
    const afterCols = (await db.listCollections()).sort((a, b) => a.id.localeCompare(b.id));
    let sweptAny = false;
    for (const col of afterCols) {
      if (classifyCollection(col.id) !== "wipe") continue;
      const refs = await col.listDocuments();
      if (refs.length === 0) continue;
      await db.recursiveDelete(col);
      console.log(`  [SWEPT] ${col.id} (${refs.length} post-delete trigger docs)`);
      sweptAny = true;
    }
    if (sweptAny) {
      console.log("  Post-delete trigger sweep complete.");
    }
  }

  console.log("\nStep 3: Pruning non-portal Firebase Auth accounts...");
  const authUsers = await listAllAuthUsers(auth);
  const toDeleteUids = authUsers.filter((u) => !ctx.preservedPortalUids.has(u.uid)).map((u) => u.uid);
  if (!dryRun && toDeleteUids.length > 0) {
    for (let i = 0; i < toDeleteUids.length; i += 100) {
      const chunk = toDeleteUids.slice(i, i + 100);
      const res = await auth.deleteUsers(chunk);
      if (res.failureCount > 0) {
        console.warn(`  Auth deletion had ${res.failureCount} errors:`, res.errors.map((e) => e.error.message));
      }
    }
  }
  console.log(`  [${dryRun ? "WOULD DELETE" : "DELETED"}] ${toDeleteUids.length} non-portal Auth accounts (kept ${authUsers.length - toDeleteUids.length} portal accounts)`);

  console.log("\nStep 4: Pruning app-user Firebase Storage files...");
  const storageInfo = await listStorageFilesSafe(storage, projectId);
  const filesToDelete = storageInfo.files.filter((f) => shouldDeleteStoragePath(f.name, ctx.preservedPortalUids));
  if (!dryRun && filesToDelete.length > 0) {
    await mapWithConcurrency(filesToDelete, 16, (file) => file.delete({ignoreNotFound: true}));
  }
  console.log(`  [${dryRun ? "WOULD DELETE" : "DELETED"}] ${filesToDelete.length} app Storage files in ${storageInfo.bucketName ?? "(no bucket)"}`);
  console.log(`\nReset ${dryRun ? "dry-run " : ""}complete.`);
}

// ---------- Heavy-Load Simulation Helpers ----------

const FIRST_NAMES = [
  "Althea", "Angelo", "Bea", "Carlo", "Clarisse", "Christian", "Danica", "Daniel",
  "Erica", "Francis", "Gabriel", "Hannah", "Ian", "Jasmine", "Jerome", "Joshua",
  "Katrina", "Kenneth", "Kristine", "Kyle", "Lorraine", "Mark", "Marjorie", "Miguel",
  "Nicole", "Paolo", "Patricia", "Rafael", "Rhea", "Rico", "Samantha", "Shaira",
  "Trisha", "Vincent", "Yna", "Zack", "Aira", "Bryan", "Camille", "Derrick",
];

const LAST_NAMES = [
  "Aquino", "Bautista", "Castillo", "Cruz", "De Guzman", "Dela Cruz", "Diaz", "Domingo",
  "Estrada", "Fernandez", "Flores", "Garcia", "Gomez", "Gonzales", "Hernandez", "Lopez",
  "Manalo", "Mendoza", "Morales", "Navarro", "Ocampo", "Pascual", "Perez", "Ramos",
  "Reyes", "Rivera", "Rosario", "Salazar", "Santos", "Soriano", "Torres", "Valdez",
  "Velasco", "Villanueva", "Villar", "Zamora",
];

const YEAR_LEVELS = ["1st Year", "2nd Year", "3rd Year", "4th Year"];

const MOOD_DEFS = {
  great: {label: "Great", level: 5},
  excited: {label: "Excited", level: 5},
  okay: {label: "Okay", level: 4},
  tired: {label: "Tired", level: 3},
  stressed: {label: "Stressed", level: 2},
  sad: {label: "Sad", level: 1},
  angry: {label: "Angry", level: 1},
};

const MOOD_NOTES = {
  great: ["Productive classes today!", "Finished group project ahead of time.", "Had a great study session with classmates."],
  excited: ["Looking forward to campus week!", "Passed our major quiz today!", "Excited for the upcoming PACC wellness talk."],
  okay: ["Regular school day, managing tasks fine.", "Steady pace today.", "Keeping up with lectures."],
  tired: ["Late night reviewing for exams.", "Back-to-back lab classes today.", "Need better sleep tonight."],
  stressed: ["Multiple deadlines piling up this week.", "Feeling pressured about upcoming exams.", "Heavy thesis and coursework load."],
  sad: ["Feeling overwhelmed and drained today.", "Missing home and struggling to focus.", "Tough week balancing requirements."],
  angry: ["Frustrated with group project delays.", "Overloaded schedule today.", "Feeling burnt out from non-stop deadlines."],
};

const FORUM_SEED_POSTS = [
  {space: "open_forum", topic: "academic_stress", cat: "School Pressure", msg: "Anyone else juggling three major exams and a capstone defense this week? Sharing a quick reminder to hydrate and take 5-minute breaks between study blocks."},
  {space: "open_forum", topic: "academic_stress", cat: "Stress", msg: "Using Pomodoro (25 min study, 5 min stretch) actually kept me sane during midterms. Hope it helps someone else here too!"},
  {space: "open_forum", topic: "mental_wellness", cat: "Self-care", msg: "Tried the MindMate guided breathing session before my morning lecture and my heart rate slowed right down."},
  {space: "open_forum", topic: "mental_wellness", cat: "Anxiety", msg: "Learning that resting for an evening is not laziness—it is how we recover enough to keep going tomorrow."},
  {space: "open_forum", topic: "peer_support", cat: "Gratitude", msg: "Shoutout to my blockmates who shared their reviewer notes when I had to take a mental health day. Small kindnesses matter a lot."},
  {space: "open_forum", topic: "peer_support", cat: "Support", msg: "If today felt heavier than usual, you still showed up and that counts. Sending calm energy to everyone on campus!"},
  {space: "general", topic: null, cat: "Mental Health", msg: "Friendly reminder that PACC counseling sessions are confidential and genuinely welcoming. Booking my first session was worth it."},
  {space: "general", topic: null, cat: "Stress", msg: "How do you wind down after clinical duty or long lab hours without doomscrolling until 2 AM?"},
];

const FORUM_COMMENTS = [
  "Thank you for sharing this—needed to hear it today!",
  "Pomodoro plus turning off phone notifications saved my week too.",
  "Rooting for you! One requirement at a time.",
  "The breathing timer in MindMate really helps before recitations.",
  "You are not alone in this. Take a quick walk outside if you can!",
];

const INQUIRY_SERVICES = [
  {service: "Counseling Service", category: "Appointment Inquiry", subject: "Individual counseling session request", msg: "Good day! I would like to inquire about Counseling Service, specifically Appointment Inquiry. May I ask what information and assistance PACC provides?"},
  {service: "Testing Service", category: "Testing Schedule", subject: "Psychological testing schedule", msg: "Good day! I would like to inquire about Testing Service, specifically Testing Schedule."},
  {service: "Career Guidance and Placement Service", category: "Career Planning", subject: "Career readiness & OJT clearance", msg: "Good day! I would like to inquire about Career Guidance and Placement Service, specifically Career Planning."},
  {service: "Information Service", category: "Educational Field", subject: "Study skills workshop inquiry", msg: "Good day! I would like to inquire about Information Service, specifically the Educational Field."},
  {service: "Follow-up Service", category: "Shifting of Course", subject: "Guidance interview for course shifting", msg: "Good day! I would like to inquire about Follow-up Service, specifically Shifting of Course."},
  {service: "Individual Inventory Service", category: "Required Forms", subject: "Student inventory form completion", msg: "Good day! I would like to inquire about Individual Inventory Service, specifically Required Forms."},
];

const APPOINTMENT_CONCERNS = [
  "Academic workload and exam anxiety",
  "Time management and thesis burnout",
  "Difficulty sleeping before major exams",
  "Personal adjustment and peer stress",
  "Career planning and OJT readiness",
  "Follow-up wellness check-in",
  "Managing work-life balance and fatigue",
];

function buildQuickAnswers(rng, strainLevel) {
  // strainLevel: 0 (well supported) .. 1 (high strain)
  return assessmentCatalog.QUICK_QUESTIONS.map((q) => {
    const opts = q.options;
    const isRisk = q.direction === "risk";
    // Higher value on risk = more strain; lower value on protective = more strain.
    const sorted = [...opts].sort((a, b) => (isRisk ? a.value - b.value : b.value - a.value));
    const target = Math.min(0.99, Math.max(0.01, strainLevel + (rng() - 0.5) * 0.35));
    const idx = Math.min(sorted.length - 1, Math.floor(target * sorted.length));
    const chosen = sorted[idx];
    return {questionId: q.id, optionId: chosen.id, value: chosen.value};
  });
}

const V4_CODES = [
  {code: "stronglyDisagree", value: 1},
  {code: "disagree", value: 2},
  {code: "agree", value: 3},
  {code: "stronglyAgree", value: 4},
];

function buildV4Answers(rng, items, strainLevel) {
  return items.map((item) => {
    const isRisk = item.direction === "risk";
    // Higher concern = higher value for risk, lower value for protective.
    const ordered = isRisk ? V4_CODES : [...V4_CODES].reverse();
    const target = Math.min(0.99, Math.max(0.01, strainLevel + (rng() - 0.5) * 0.4));
    const idx = Math.min(ordered.length - 1, Math.floor(target * ordered.length));
    const chosen = ordered[idx];
    return {
      itemId: item.id,
      responseCode: chosen.code,
      responseValue: chosen.value,
      skipped: false,
    };
  });
}

async function cmdSeedHeavy(db, projectId, {dryRun, seed}) {
  const rng = mulberry32(seed);
  const batchId = `sim_${seed}_${Date.now()}`;
  const anchor = new Date();
  const writer = new BatchWriter(db, {dryRun});

  console.log(`\n=== MindMate Heavy-Load Demo Seeder (${projectId})${dryRun ? " [DRY RUN]" : ""} ===`);
  console.log(`Batch ID: ${batchId} | PRNG seed: ${seed}`);

  // 1. Read live campus setup & portal accounts from Firestore
  const [ctx, collegesSnap, coursesSnap, yearsSnap] = await Promise.all([
    resolvePreservedPortalContext(db),
    db.collection("colleges").get(),
    db.collection("courses").get(),
    db.collection("counseling_population").get(),
  ]);

  const colleges = collegesSnap.docs
    .filter((d) => d.data().active !== false)
    .map((d) => ({id: d.id, code: String(d.data().code ?? ""), name: String(d.data().name ?? d.id)}));
  if (!colleges.length) {
    throw new Error("No active colleges found in Firestore. Preserve/configure colleges before seeding.");
  }

  const coursesByCollege = new Map();
  for (const d of coursesSnap.docs) {
    const data = d.data();
    if (data.active === false) continue;
    const cid = String(data.collegeId ?? "");
    if (!coursesByCollege.has(cid)) coursesByCollege.set(cid, []);
    coursesByCollege.get(cid).push({id: d.id, code: String(data.code ?? ""), name: String(data.name ?? d.id)});
  }

  const currentYearDoc = yearsSnap.docs.find((d) => d.data().status === "current") ?? yearsSnap.docs[0];
  const schoolYear = currentYearDoc?.id ?? "2026-2027";
  const counselors = ctx.preservedPortalUsers.filter((u) => u.role === "counselor");
  const primaryCounselor = counselors[0] ?? ctx.preservedPortalUsers[0];
  const superAdminUid = ctx.superAdminUid || ctx.preservedPortalUsers[0]?.uid || "admin";

  console.log(`Loaded live setup: ${colleges.length} colleges, ${coursesSnap.size} courses, AY ${schoolYear}, ${counselors.length} counselor(s).`);

  // Ensure counseling_population for current year has population numbers if currently unconfigured.
  const currentPopData = currentYearDoc?.data() ?? {};
  const existingPops = currentPopData.populations && typeof currentPopData.populations === "object"
    ? currentPopData.populations
    : {};
  if (Object.keys(existingPops).length === 0 && currentYearDoc) {
    const seededPops = {};
    for (const c of colleges) seededPops[c.name] = 280 + Math.floor(rng() * 420);
    await writer.set(currentYearDoc.ref, {populations: seededPops, updatedAt: Timestamp.fromDate(anchor)}, {merge: true});
  }

  // 2. Build 300 simulated user personas in memory FIRST (before writing users so we can seed announcements & forum cleanly first!)
  const demoUsers = [];
  const totalStudents = 240;
  const totalTeaching = 40;
  const totalNonTeaching = 20;

  const highStrainCollegeCodes = new Set(["CITE", "CEA", "CHS", "CCJE"]);

  for (let i = 1; i <= totalStudents + totalTeaching + totalNonTeaching; i++) {
    const isStudent = i <= totalStudents;
    const isTeaching = !isStudent && i <= totalStudents + totalTeaching;
    const popRole = isStudent ? "student" : isTeaching ? "teaching" : "nonTeaching";
    const legacyRole = isStudent ? "student" : isTeaching ? "faculty" : "staff";

    const college = colleges[(i - 1) % colleges.length];
    const collegeCourses = coursesByCollege.get(college.id) ?? [];
    const course = collegeCourses.length ? collegeCourses[(i - 1) % collegeCourses.length] : null;
    const firstName = FIRST_NAMES[(i * 7 + Math.floor(rng() * FIRST_NAMES.length)) % FIRST_NAMES.length];
    const lastName = LAST_NAMES[(i * 11 + Math.floor(rng() * LAST_NAMES.length)) % LAST_NAMES.length];
    const fullName = `${firstName} ${lastName}`;
    const uid = `${DEMO_SEED_PREFIX}${popRole}_${String(i).padStart(3, "0")}`;
    const schoolId = isStudent ? `2026-${String(1000 + i).padStart(4, "0")}` : null;
    const employeeId = !isStudent ? `EMP-SIM-${String(100 + i)}` : null;
    const email = isStudent
      ? `${schoolId}@students.mindmate.local`
      : `demo.${popRole.toLowerCase()}.${String(i).padStart(3, "0")}@ucu.edu.demo`;
    const publicUserId = `USR-SIM${String(i).padStart(3, "0")}`;
    const yearLevel = isStudent ? YEAR_LEVELS[i % YEAR_LEVELS.length] : null;

    // Assign realistic wellness profile: ~14% elevated strain, ~22% moderate/watch, ~64% steady/positive
    const collegeBoost = highStrainCollegeCodes.has(college.code) ? 0.08 : 0;
    const r = rng();
    const strainTier = r < (0.12 + collegeBoost) ? "elevated" : r < (0.34 + collegeBoost) ? "watch" : "steady";
    const baseStrain = strainTier === "elevated" ? 0.78 : strainTier === "watch" ? 0.52 : 0.24;

    demoUsers.push({
      index: i,
      uid,
      popRole,
      legacyRole,
      firstName,
      lastName,
      fullName,
      email,
      schoolId,
      employeeId,
      publicUserId,
      college,
      course,
      yearLevel,
      strainTier,
      baseStrain,
      activeDateKeys: new Set(),
      lastActiveAt: null,
    });
  }

  // ---------- PHASE A: Announcements & Forum FIRST (zero notification fan-out before app users exist!) ----------
  const sampleAnnouncements = [
    {
      id: `${DEMO_SEED_PREFIX}ann_01`,
      kind: "link",
      postType: "announcement",
      audienceRoles: ["student", "teaching", "nonTeaching"],
      mediaType: "standard",
      title: "UCU PACC Official Facebook Updates",
      body: "Follow our official Psychological Assessment and Counseling Center page for campus wellness advisories and live announcements.",
      sourceUrl: "https://www.facebook.com/UCUPACC",
      imageUrl: "",
      embedProvider: "facebook",
      embedType: "page",
      embedUrl: "https://www.facebook.com/plugins/page.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC&tabs=timeline&width=500&height=520&small_header=false&adapt_container_width=true&hide_cover=false&show_facepile=false",
      daysAgo: 1,
    },
    {
      id: `${DEMO_SEED_PREFIX}ann_02`,
      kind: "original",
      postType: "announcement",
      audienceRoles: ["student"],
      mediaType: "standard",
      title: "Finals Week Wellness & De-Stress Lounge Open",
      body: "Drop by the PACC Lounge Monday–Friday from 9:00 AM to 4:00 PM for quiet study space, guided breathing breaks, and brief counselor check-ins.",
      sourceUrl: "",
      imageUrl: "",
      daysAgo: 3,
    },
    {
      id: `${DEMO_SEED_PREFIX}ann_03`,
      kind: "original",
      postType: "information",
      audienceRoles: ["student", "teaching", "nonTeaching"],
      mediaType: "standard",
      title: "How to Book a Confidential PACC Counseling Session",
      body: "Use the Appointments tab in MindMate to view live counselor availability, choose a slot, and receive confirmation reminders directly on your phone.",
      sourceUrl: "",
      imageUrl: "",
      daysAgo: 8,
    },
    {
      id: `${DEMO_SEED_PREFIX}ann_04`,
      kind: "original",
      postType: "announcement",
      audienceRoles: ["teaching", "nonTeaching"],
      mediaType: "standard",
      title: "Faculty & Staff Workplace Well-Being Reflection Week",
      body: "Teaching and non-teaching personnel are invited to take the 7-day workplace well-being reflection inside MindMate and join Friday's resilience seminar.",
      sourceUrl: "",
      imageUrl: "",
      daysAgo: 14,
    },
    {
      id: `${DEMO_SEED_PREFIX}ann_05`,
      kind: "original",
      postType: "information",
      audienceRoles: ["student"],
      mediaType: "standard",
      title: "Career Guidance & OJT Readiness Orientation Schedule",
      body: "Graduating students may now book career planning consultations and graduation clearance guidance interviews via PACC Services.",
      sourceUrl: "",
      imageUrl: "",
      daysAgo: 21,
    },
    {
      id: `${DEMO_SEED_PREFIX}ann_06`,
      kind: "link",
      postType: "information",
      audienceRoles: ["student", "teaching", "nonTeaching"],
      mediaType: "video",
      title: "3-Minute Box Breathing Technique for Exam Calm",
      body: "Watch this short guided breathing clip before exams or stressful deadlines.",
      sourceUrl: "https://www.youtube.com/watch?v=tEmt1Znux58",
      imageUrl: "https://i.ytimg.com/vi/tEmt1Znux58/hqdefault.jpg",
      daysAgo: 30,
    },
  ];

  for (const ann of sampleAnnouncements) {
    const ts = manilaTimestamp(isoDateOffset(anchor, -ann.daysAgo), 9, 30);
    await writer.set(db.collection("announcements").doc(ann.id), {
      kind: ann.kind,
      postType: ann.postType,
      audienceRoles: ann.audienceRoles,
      mediaType: ann.mediaType,
      title: ann.title,
      body: ann.body,
      sourceUrl: ann.sourceUrl,
      imageUrl: ann.imageUrl,
      ...(ann.embedProvider ? {embedProvider: ann.embedProvider, embedType: ann.embedType, embedUrl: ann.embedUrl} : {}),
      status: "published",
      authorId: superAdminUid,
      createdAt: ts,
      publishedAt: ts,
      updatedAt: ts,
      revision: 1,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // Open Forum profiles & 65 posts + 180 comments + 350 interactions + 8 moderation reports
  const forumUsers = demoUsers.slice(0, 65);
  for (let i = 0; i < forumUsers.length; i++) {
    const u = forumUsers[i];
    const alias = `CampusPeer ${String(i + 1).padStart(2, "0")}`;
    const aliasKey = alias.toLowerCase();
    const createdAt = manilaTimestamp(isoDateOffset(anchor, -60 + (i % 40)), 10, 0);
    await writer.set(db.collection("secret_chat_profiles").doc(u.uid), {
      userId: u.uid,
      alias,
      aliasKey,
      notificationsEnabled: true,
      createdAt,
      updatedAt: createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(db.collection("secret_chat_aliases").doc(aliasKey), {
      userId: u.uid,
      alias,
      createdAt,
      updatedAt: createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(db.collection("secret_chat_profile_stats").doc(u.uid), {
      userId: u.uid,
      postCount: 1,
      likesReceived: 3 + (i % 7),
      commentsReceived: 2 + (i % 4),
      updatedAt: createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  let commentCounter = 0;
  let interactionCounter = 0;
  for (let i = 0; i < 65; i++) {
    const author = forumUsers[i];
    const template = FORUM_SEED_POSTS[i % FORUM_SEED_POSTS.length];
    const postId = `${DEMO_SEED_PREFIX}post_${String(i + 1).padStart(3, "0")}`;
    const createdIso = isoDateOffset(anchor, -Math.floor((i * 70) / 65));
    const createdAt = manilaTimestamp(createdIso, 9 + (i % 11), (i * 7) % 60);
    const numComments = i < 40 ? 3 : 2;
    const numLikes = 3 + (i % 6);

    await writer.set(db.collection("secret_chats").doc(postId), {
      authorId: author.uid,
      alias: `CampusPeer ${String(i + 1).padStart(2, "0")}`,
      category: template.cat,
      forumSpace: template.space,
      ...(template.topic ? {openForumTopic: template.topic} : {}),
      message: template.msg,
      moderationStatus: "active",
      likeCount: numLikes,
      commentCount: numComments,
      saveCount: 1 + (i % 3),
      createdAt,
      updatedAt: createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });

    for (let c = 0; c < numComments; c++) {
      commentCounter++;
      const commenter = forumUsers[(i + c + 3) % forumUsers.length];
      const commentId = `${DEMO_SEED_PREFIX}comment_${String(commentCounter).padStart(4, "0")}`;
      const cTs = Timestamp.fromMillis(createdAt.toMillis() + (c + 1) * 35 * 60 * 1000);
      await writer.set(db.collection("secret_chat_comments").doc(commentId), {
        postId,
        authorId: commenter.uid,
        alias: `CampusPeer ${String(((i + c + 3) % forumUsers.length) + 1).padStart(2, "0")}`,
        message: FORUM_COMMENTS[(i + c) % FORUM_COMMENTS.length],
        moderationStatus: "active",
        createdAt: cTs,
        updatedAt: cTs,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }

    for (let l = 0; l < numLikes && interactionCounter < 350; l++) {
      interactionCounter++;
      const liker = forumUsers[(i + l + 5) % forumUsers.length];
      await writer.set(db.collection("secret_chat_interactions").doc(`${liker.uid}_${postId}`), {
        userId: liker.uid,
        postId,
        liked: true,
        saved: l === 0,
        updatedAt: createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }

    if (i < 8) {
      const reporter = forumUsers[(i + 12) % forumUsers.length];
      const reportId = `${DEMO_SEED_PREFIX}report_${String(i + 1).padStart(2, "0")}`;
      const status = i < 3 ? "open" : "reviewed";
      await writer.set(db.collection("secret_chat_reports").doc(reportId), {
        targetType: "post",
        targetId: postId,
        postId,
        reporterId: reporter.uid,
        reason: i % 2 === 0 ? "Needs counselor review" : "Off-topic content",
        status,
        createdAt,
        updatedAt: createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
      await writer.set(db.collection("secret_chat_report_summaries").doc(`post_${postId}`), {
        targetType: "post",
        targetId: postId,
        postId,
        reportCount: 1,
        openReportCount: status === "open" ? 1 : 0,
        status,
        latestReason: i % 2 === 0 ? "Needs counselor review" : "Off-topic content",
        updatedAt: createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
  }

  // Flush Phase A and briefly wait before creating users so async announcement/forum triggers
  // finish while 0 app users exist (avoiding 1,800+ synthetic notification docs).
  await writer.flush();
  if (!dryRun) {
    await new Promise((resolve) => setTimeout(resolve, 4000));
  }

  // ---------- PHASE B: Daily Mood Logs (3,600+ across 12 weeks) ----------
  const dailyActivityMap = new Map(); // isoDate -> {eventCount, userSet}
  const trackDailyActivity = (isoDate, uid) => {
    let entry = dailyActivityMap.get(isoDate);
    if (!entry) {
      entry = {eventCount: 0, users: new Set()};
      dailyActivityMap.set(isoDate, entry);
    }
    entry.eventCount++;
    entry.users.add(uid);
  };

  let moodEntriesCount = 0;
  let legacyMoodsCount = 0;

  for (const u of demoUsers) {
    // 12 weeks = 84 days
    for (let d = 83; d >= 0; d--) {
      const isoDate = isoDateOffset(anchor, -d);
      const dow = manilaDayOfWeek(isoDate); // 0=Sun, 1..6=Mon..Sat
      // Small Sunday sample (~3%) to exercise Sunday exclusion badge; ~16-24% check-in rate on Mon-Sat
      const weekIndex = Math.floor((83 - d) / 7); // 0..11 (11 is current active week)
      const isMidtermPeak = weekIndex === 4 || weekIndex === 5;
      const isFinalsPeak = weekIndex >= 10;

      let prob;
      if (dow === 0) {
        prob = u.index <= 25 ? 0.04 : 0;
      } else if (u.strainTier === "elevated" && isFinalsPeak) {
        prob = 0.65; // Ensures elevated students clearly log 3-5 days in current week
      } else if (u.strainTier === "watch" && isFinalsPeak) {
        prob = 0.45;
      } else {
        prob = u.popRole === "student" ? 0.16 : 0.13;
      }
      if (rng() > prob) continue;

      let effectiveStrain = u.baseStrain;
      if (isMidtermPeak) effectiveStrain = Math.min(0.95, effectiveStrain + 0.18);
      if (isFinalsPeak) effectiveStrain = Math.min(0.96, effectiveStrain + 0.22);
      if (dow === 1 || dow === 4 || dow === 5) effectiveStrain = Math.min(0.96, effectiveStrain + 0.06);

      let moodKey;
      if (effectiveStrain > 0.72) {
        moodKey = pickWeighted(rng, [
          {value: "stressed", weight: 46},
          {value: "sad", weight: 22},
          {value: "angry", weight: 10},
          {value: "tired", weight: 14},
          {value: "okay", weight: 6},
          {value: "great", weight: 2},
        ]);
      } else if (effectiveStrain > 0.45) {
        moodKey = pickWeighted(rng, [
          {value: "stressed", weight: 24},
          {value: "tired", weight: 24},
          {value: "sad", weight: 10},
          {value: "okay", weight: 26},
          {value: "great", weight: 10},
          {value: "excited", weight: 4},
          {value: "angry", weight: 2},
        ]);
      } else {
        moodKey = pickWeighted(rng, [
          {value: "great", weight: 30},
          {value: "excited", weight: 16},
          {value: "okay", weight: 34},
          {value: "tired", weight: 12},
          {value: "stressed", weight: 6},
          {value: "sad", weight: 2},
        ]);
      }

      const def = MOOD_DEFS[moodKey];
      const hour = 8 + Math.floor(rng() * 12);
      const minute = Math.floor(rng() * 60);
      const ts = manilaTimestamp(isoDate, hour, minute);
      const useExpression = rng() < 0.25;
      const note = pick(rng, MOOD_NOTES[moodKey]);

      u.activeDateKeys.add(isoDate);
      if (!u.lastActiveAt || ts.toMillis() > u.lastActiveAt.toMillis()) {
        u.lastActiveAt = ts;
      }
      trackDailyActivity(isoDate, u.uid);

      // Write recent 6 weeks to Mood V2 (`moodEntries`) and earlier 6 weeks to legacy `moods`
      // (zero duplicate (userId, dateKey) across collections!).
      if (d < 42) {
        moodEntriesCount++;
        const entryId = `${DEMO_SEED_PREFIX}moodv2_${u.uid}_${compactDateKey(isoDate)}`;
        await writer.set(db.collection("moodEntries").doc(entryId), {
          userId: u.uid,
          level: def.level,
          label: def.label,
          note,
          dateKey: isoDate,
          timezone: "Asia/Manila",
          entryMethod: useExpression ? "expression_assisted" : "manual",
          expressionAssistUsed: useExpression,
          expressionSuggestionAccepted: useExpression ? rng() < 0.8 : false,
          expressionModelVersion: useExpression ? "justinshenk_fer_tflite_v1" : null,
          clientRequestId: randomUUID(),
          createdAt: ts,
          recordedAt: ts,
          demoSeed: true,
          demoSeedBatchId: batchId,
        });
      } else {
        legacyMoodsCount++;
        const moodId = `daily_${u.uid}_${compactDateKey(isoDate)}`;
        await writer.set(db.collection("moods").doc(moodId), {
          userId: u.uid,
          level: def.level,
          label: def.label,
          note,
          dateKey: isoDate,
          timezone: "Asia/Manila",
          ...(useExpression
            ? {
                entryMethod: "expression_assisted",
                expressionAssistUsed: true,
                expressionSuggestionAccepted: rng() < 0.8,
                expressionModelVersion: "justinshenk_fer_tflite_v1",
              }
            : {}),
          createdAt: ts,
          demoSeed: true,
          demoSeedBatchId: batchId,
        });
      }
    }
  }

  // ---------- PHASE C: Pre-create Public User IDs + Write 300 Users + Roster ----------
  for (const u of demoUsers) {
    const joinedIso = isoDateOffset(anchor, -85 + (u.index % 30));
    const createdAt = manilaTimestamp(joinedIso, 9, 0);
    const activeKeys = [...u.activeDateKeys].sort();
    const lastActiveAt = u.lastActiveAt ?? createdAt;

    await writer.set(db.collection("public_user_id_reservations").doc(u.publicUserId), {
      userId: u.uid,
      createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(db.collection("user_public_ids").doc(u.uid), {
      publicUserId: u.publicUserId,
      createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });

    await writer.set(db.collection("users").doc(u.uid), {
      id: u.uid,
      email: u.email,
      name: u.fullName,
      fullName: u.fullName,
      firstName: u.firstName,
      lastName: u.lastName,
      ...(u.schoolId ? {schoolId: u.schoolId, studentNumber: u.schoolId} : {}),
      ...(u.employeeId ? {employeeId: u.employeeId} : {}),
      collegeId: u.college.id,
      college: u.college.name,
      department: u.college.name,
      ...(u.course ? {courseId: u.course.id, course: u.course.name} : {}),
      ...(u.yearLevel ? {yearLevel: u.yearLevel} : {}),
      role: u.legacyRole,
      populationRole: u.popRole,
      declaredRole: u.popRole,
      accessRole: "appUser",
      accountStatus: "active",
      verificationStatus: "verified",
      profileVersion: 3,
      profileSetupCompleted: true,
      quickAssessmentCompleted: u.index <= 210,
      quickAssessmentCompletedAt: u.index <= 210 ? createdAt : null,
      rosterLinked: u.popRole === "student",
      dayStreak: Math.min(14, activeKeys.length),
      longestStreak: Math.min(21, activeKeys.length + 2),
      activeDateKeys: activeKeys.slice(-35),
      lastActivityDateKey: activeKeys[activeKeys.length - 1] ?? joinedIso,
      lastActiveAt,
      createdAt,
      updatedAt: lastActiveAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });

    if (u.popRole === "student" && u.schoolId) {
      const normId = u.schoolId.replace(/[^A-Z0-9]/gi, "").toUpperCase();
      await writer.set(db.collection("student_id_reservations").doc(normId), {
        userId: u.uid,
        schoolId: u.schoolId,
        createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
      const dobYear = 2002 + (u.index % 5);
      const dobMonth = String(1 + (u.index % 12)).padStart(2, "0");
      const dobDay = String(1 + ((u.index * 3) % 28)).padStart(2, "0");
      const dobKey = `${dobYear}-${dobMonth}-${dobDay}`;
      const surnameNorm = u.lastName.toLowerCase().replace(/[^a-z0-9]/g, "");
      await writer.set(db.collection("student_roster").doc(normId), {
        studentNo: u.schoolId,
        studentKey: normId,
        studentNumber: u.schoolId,
        studentNumberKey: normId,
        firstName: u.firstName,
        middleName: "",
        surname: u.lastName,
        surnameNormalized: surnameNorm,
        lastName: u.lastName,
        fullName: u.fullName,
        dateOfBirth: Timestamp.fromDate(new Date(`${dobKey}T00:00:00Z`)),
        dateOfBirthKey: dobKey,
        collegeId: u.college.id,
        college: u.college.name,
        collegeName: u.college.name,
        departmentId: u.college.id,
        department: u.college.name,
        courseId: u.course?.id ?? "",
        course: u.course?.name ?? "",
        courseName: u.course?.name ?? "",
        yearLevel: u.yearLevel,
        contactEmail: u.email,
        schoolYear,
        status: "active",
        activated: true,
        userId: u.uid,
        claimedByUid: u.uid,
        claimedAt: createdAt,
        createdAt,
        updatedAt: createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
      await writer.set(db.collection("student_personal_info").doc(u.uid), {
        userId: u.uid,
        studentNumber: u.schoolId,
        contactNumber: `0917${String(1000000 + u.index * 7919).slice(-7)}`,
        address: "Urdaneta City, Pangasinan",
        sex: u.index % 2 === 0 ? "Female" : "Male",
        createdAt,
        updatedAt: createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
  }

  // 5 Unclaimed Demo Roster Records for Live Onboarding / Activation Demos!
  for (let r = 1; r <= 5; r++) {
    const id = `DEMO-2026-00${r}`;
    const norm = id.replace(/[^A-Z0-9]/gi, "").toUpperCase();
    const college = colleges[(r - 1) % colleges.length];
    const course = (coursesByCollege.get(college.id) ?? [])[0];
    const nowTs = Timestamp.fromDate(anchor);
    const dobKey = `2005-0${r}-1${r}`;
    await writer.set(db.collection("student_roster").doc(norm), {
      studentNo: id,
      studentKey: norm,
      studentNumber: id,
      studentNumberKey: norm,
      firstName: `DemoStudent${r}`,
      middleName: "",
      surname: "UCU",
      surnameNormalized: "ucu",
      lastName: "UCU",
      fullName: `DemoStudent${r} UCU`,
      dateOfBirth: Timestamp.fromDate(new Date(`${dobKey}T00:00:00Z`)),
      dateOfBirthKey: dobKey,
      collegeId: college.id,
      college: college.name,
      collegeName: college.name,
      departmentId: college.id,
      department: college.name,
      courseId: course?.id ?? "",
      course: course?.name ?? "",
      courseName: course?.name ?? "",
      yearLevel: YEAR_LEVELS[(r - 1) % YEAR_LEVELS.length],
      contactEmail: `demo.student${r}@ucu.edu.ph`,
      schoolYear,
      status: "active",
      activated: false,
      userId: null,
      claimedByUid: null,
      createdAt: nowTs,
      updatedAt: nowTs,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // ---------- PHASE D: 330 Server-Scored Assessments + Reports + Status Summaries ----------
  let quickCount = 0;
  let fullCount = 0;
  for (const u of demoUsers) {
    // 210 Quick assessments
    if (u.index <= 210) {
      quickCount++;
      const answers = buildQuickAnswers(rng, u.baseStrain);
      const calc = assessmentCalc.calculateQuick(u.popRole, u.fullName, answers);
      const subIso = isoDateOffset(anchor, -Math.floor(rng() * 75) - 1);
      const ts = manilaTimestamp(subIso, 10 + (u.index % 8), 15);
      await writer.set(db.collection("assessments").doc(`quick_${u.uid}`), {
        userId: u.uid,
        type: "quick",
        role: u.popRole,
        populationRole: u.popRole,
        ...calc,
        responses: calc.responses,
        calculationAuthority: "server",
        verificationStatus: "verified",
        algorithmVersion: calc.algorithmVersion,
        questionSetVersion: calc.questionSetVersion,
        serverAlgorithmVersion: calc.algorithmVersion,
        serverQuestionSetVersion: calc.questionSetVersion,
        submissionId: `${DEMO_SEED_PREFIX}quick_${u.index}`,
        submissionHash: createHash("sha256").update(JSON.stringify({uid: u.uid, answers})).digest("hex"),
        createdAt: ts,
        submittedAt: ts,
        verifiedAt: ts,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }

    // 120 Full V4 assessments (80 students, 25 teaching, 15 non-teaching)
    const shouldFull =
      (u.popRole === "student" && u.index <= 80) ||
      (u.popRole === "teaching" && u.index <= 265) ||
      (u.popRole === "nonTeaching" && u.index <= 295);
    if (shouldFull) {
      fullCount++;
      const subIso = isoDateOffset(anchor, -Math.floor(rng() * 56) - 1);
      const ts = manilaTimestamp(subIso, 13 + (u.index % 6), 20);
      let items;
      let result;
      let instrumentVersion;
      if (u.popRole === "student") {
        items = studentV4Catalog.STUDENT_V4_ITEMS;
        const answers = buildV4Answers(rng, items, u.baseStrain);
        result = studentV4Calc.calculateStudentV4(answers);
        instrumentVersion = studentV4Catalog.STUDENT_V4_INSTRUMENT_VERSION;
        const subId = `${DEMO_SEED_PREFIX}v4_${u.index}`;
        await writer.set(db.collection("assessments").doc(`full_${u.uid}_${subId}`), {
          userId: u.uid,
          type: "student",
          role: "student",
          populationRole: "student",
          ...result,
          responses: answers,
          calculationAuthority: "server",
          verificationStatus: "verified",
          algorithmVersion: result.algorithmVersion,
          questionSetVersion: result.questionSetVersion,
          serverAlgorithmVersion: result.algorithmVersion,
          serverQuestionSetVersion: result.questionSetVersion,
          submissionId: subId,
          submissionHash: createHash("sha256").update(JSON.stringify({uid: u.uid, instrumentVersion, answers})).digest("hex"),
          createdAt: ts,
          submittedAt: ts,
          verifiedAt: ts,
          demoSeed: true,
          demoSeedBatchId: batchId,
        });
      } else if (u.popRole === "teaching") {
        items = workplaceV4Catalog.TEACHING_V4_ITEMS;
        const answers = buildV4Answers(rng, items, u.baseStrain);
        result = workplaceV4Calc.calculateTeachingV4(answers);
        instrumentVersion = workplaceV4Catalog.TEACHING_V4_INSTRUMENT_VERSION;
        const subId = `${DEMO_SEED_PREFIX}v4_${u.index}`;
        await writer.set(db.collection("assessments").doc(`full_${u.uid}_${subId}`), {
          userId: u.uid,
          type: "teaching personnel",
          role: "teaching",
          populationRole: "teaching",
          ...result,
          responses: answers,
          calculationAuthority: "server",
          verificationStatus: "verified",
          algorithmVersion: result.algorithmVersion,
          questionSetVersion: result.questionSetVersion,
          serverAlgorithmVersion: result.algorithmVersion,
          serverQuestionSetVersion: result.questionSetVersion,
          submissionId: subId,
          submissionHash: createHash("sha256").update(JSON.stringify({uid: u.uid, instrumentVersion, answers})).digest("hex"),
          createdAt: ts,
          submittedAt: ts,
          verifiedAt: ts,
          demoSeed: true,
          demoSeedBatchId: batchId,
        });
      } else {
        items = workplaceV4Catalog.NON_TEACHING_V4_ITEMS;
        const answers = buildV4Answers(rng, items, u.baseStrain);
        result = workplaceV4Calc.calculateNonTeachingV4(answers);
        instrumentVersion = workplaceV4Catalog.NON_TEACHING_V4_INSTRUMENT_VERSION;
        const subId = `${DEMO_SEED_PREFIX}v4_${u.index}`;
        await writer.set(db.collection("assessments").doc(`full_${u.uid}_${subId}`), {
          userId: u.uid,
          type: "non-teaching personnel",
          role: "nonTeaching",
          populationRole: "nonTeaching",
          ...result,
          responses: answers,
          calculationAuthority: "server",
          verificationStatus: "verified",
          algorithmVersion: result.algorithmVersion,
          questionSetVersion: result.questionSetVersion,
          serverAlgorithmVersion: result.algorithmVersion,
          serverQuestionSetVersion: result.questionSetVersion,
          submissionId: subId,
          submissionHash: createHash("sha256").update(JSON.stringify({uid: u.uid, instrumentVersion, answers})).digest("hex"),
          createdAt: ts,
          submittedAt: ts,
          verifiedAt: ts,
          demoSeed: true,
          demoSeedBatchId: batchId,
        });
      }

      const overallScore = Number(result.overallScore ?? result.percentage ?? 50);
      const riskLevel = overallScore >= 65 ? "high" : overallScore >= 45 ? "moderate" : "low";
      await writer.set(db.collection("reports").doc(`${DEMO_SEED_PREFIX}report_${u.uid}`), {
        userId: u.uid,
        role: u.popRole,
        overallScore,
        riskLevel,
        summary: `7-day well-being reflection summary (${result.overallBand ?? result.band ?? riskLevel}).`,
        createdAt: ts,
        updatedAt: ts,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
      await writer.set(db.collection("admin_status_summaries").doc(u.uid), {
        userId: u.uid,
        displayName: u.fullName,
        collegeId: u.college.id,
        department: u.college.name,
        populationRole: u.popRole,
        riskLevel,
        overallScore,
        updatedAt: ts,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
  }

  // ---------- PHASE E: 180 Appointments + Queue + History + 25 Walk-Ins ----------
  const apptStatuses = [
    ...Array(95).fill("completed"),
    ...Array(25).fill("confirmed"),
    ...Array(20).fill("requested"),
    ...Array(12).fill("reschedule_proposed"),
    ...Array(15).fill("cancelled"),
    ...Array(8).fill("no_show"),
    ...Array(5).fill("declined"),
  ];

  const counselorByCollege = new Map();
  for (const c of counselors) {
    for (const cid of c.assignedCollegeIds) counselorByCollege.set(cid, c);
  }

  const activeUpcomingCount = apptStatuses.filter(
    (s) => s === "confirmed" || s === "requested" || s === "reschedule_proposed",
  ).length;
  const rescheduleProposalCount = apptStatuses.filter((s) => s === "reschedule_proposed").length;
  const existingOccupiedMillis = new Set();
  const [existingSlotsSnap, existingApptsSnap] = await Promise.all([
    db.collection("appointment_slots").get(),
    db.collection("appointments").where("status", "in", ["requested", "confirmed", "reschedule_proposed"]).get(),
  ]);
  for (const slotDoc of existingSlotsSnap.docs) {
    const d = slotDoc.data() ?? {};
    if (isDemoSeedRecord(slotDoc.id, d) || isDemoSeedRecord(String(d.appointmentId ?? ""))) continue;
    const match = /^pacc_(\d+)$/.exec(slotDoc.id);
    if (match) existingOccupiedMillis.add(Number(match[1]));
    if (d.scheduledAt instanceof Timestamp) existingOccupiedMillis.add(d.scheduledAt.toMillis());
  }
  for (const apptDoc of existingApptsSnap.docs) {
    const d = apptDoc.data() ?? {};
    if (isDemoSeedRecord(apptDoc.id, d) || d.archivedAt) continue;
    if (d.scheduledAt instanceof Timestamp) existingOccupiedMillis.add(d.scheduledAt.toMillis());
  }
  const {activeSlots, proposalSlots} = allocateDemoUpcomingSlots(
    anchor,
    activeUpcomingCount,
    rescheduleProposalCount,
    existingOccupiedMillis,
  );
  let activeSlotCursor = 0;
  let proposalSlotCursor = 0;
  const usedActiveUserIds = new Set();
  const usedPastSlotMillis = new Set();

  for (let i = 0; i < apptStatuses.length; i++) {
    const status = apptStatuses[i];
    const isUpcoming = status === "confirmed" || status === "requested" || status === "reschedule_proposed";
    let userIndex = (i * 3) % demoUsers.length;
    if (isUpcoming) {
      while (usedActiveUserIds.has(demoUsers[userIndex].uid)) {
        userIndex = (userIndex + 1) % demoUsers.length;
      }
      usedActiveUserIds.add(demoUsers[userIndex].uid);
    }
    const u = demoUsers[userIndex];
    const apptId = `${DEMO_SEED_PREFIX}appt_${String(i + 1).padStart(3, "0")}`;

    let scheduledAt;
    let timeLabel;
    let createdAt;
    let proposalSlot = null;
    if (isUpcoming) {
      const slot = activeSlots[activeSlotCursor++];
      scheduledAt = Timestamp.fromMillis(slot.millis);
      timeLabel = slot.timeLabel;
      const createdIso = isoDateOffset(anchor, Math.min(0, slot.offsetDays - (2 + (i % 4))));
      createdAt = manilaTimestamp(createdIso, 10, 0);
      if (status === "reschedule_proposed") {
        proposalSlot = proposalSlots[proposalSlotCursor++];
      }
    } else {
      let offsetDays = -(2 + Math.floor(rng() * 75));
      let hour = 9 + (i % 6);
      let candidate;
      for (let attempt = 0; attempt < 90; attempt++) {
        let schedIso = isoDateOffset(anchor, offsetDays);
        let dow = manilaDayOfWeek(schedIso);
        while (dow === 0 || dow === 6) {
          offsetDays -= 1;
          schedIso = isoDateOffset(anchor, offsetDays);
          dow = manilaDayOfWeek(schedIso);
        }
        candidate = manilaTimestamp(schedIso, hour, 0);
        if (!usedPastSlotMillis.has(candidate.toMillis())) {
          usedPastSlotMillis.add(candidate.toMillis());
          break;
        }
        hour = hour === 15 ? 9 : hour + 1;
        if (hour === 12) hour = 13;
        if (hour === 9) offsetDays -= 1;
      }
      scheduledAt = candidate;
      const createdIso = isoDateOffset(anchor, offsetDays - (1 + (i % 4)));
      createdAt = manilaTimestamp(createdIso, 10, 0);
      timeLabel = `${String(hour > 12 ? hour - 12 : hour).padStart(2, "0")}:00 ${hour >= 12 ? "PM" : "AM"}`;
    }
    const assignedCounselor = counselorByCollege.get(u.college.id) ?? primaryCounselor;
    const concern = APPOINTMENT_CONCERNS[i % APPOINTMENT_CONCERNS.length];

    const docData = {
      userId: u.uid,
      fullName: u.fullName,
      studentId: u.schoolId ?? "",
      studentVerificationStatus: "verified",
      email: u.email,
      contactNumber: `0917${String(2000000 + i * 3571).slice(-7)}`,
      preferredContactMethod: i % 2 === 0 ? "Email" : "Phone",
      collegeId: u.college.id,
      department: u.college.name,
      course: u.course?.name ?? "",
      yearLevel: u.yearLevel ?? "",
      academicYearId: schoolYear,
      scheduledAt,
      scheduledTime: timeLabel,
      location: "PACC Counseling Office, UCU",
      status,
      concern,
      counselorName: assignedCounselor?.name || "PACC Counselor",
      assignedStaffId: assignedCounselor?.uid ?? null,
      assignedCounselorId: assignedCounselor?.uid ?? null,
      scheduleRevision: status === "reschedule_proposed" ? 2 : 1,
      proposalRevision: status === "reschedule_proposed" ? 1 : 0,
      hasScheduleRevision: status === "reschedule_proposed",
      ...(status === "reschedule_proposed" && proposalSlot
        ? {
            proposedScheduledAt: Timestamp.fromMillis(proposalSlot.millis),
            proposedScheduledTime: proposalSlot.timeLabel,
            proposedBy: "counselor",
            proposalStatus: "pending",
            rescheduleReason: "Counselor schedule adjustment for college seminar.",
          }
        : {}),
      ...(status === "completed"
        ? {
            completedAt: scheduledAt,
            internalSummary: "Student engaged constructively; coping plan and follow-up self-care discussed.",
          }
        : {}),
      createdAt,
      updatedAt: status === "requested" ? createdAt : scheduledAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    };

    const apptRef = db.collection("appointments").doc(apptId);
    await writer.set(apptRef, docData);
    if (isUpcoming) {
      await writer.set(db.collection("appointment_slots").doc(`pacc_${scheduledAt.toMillis()}`), {
        appointmentId: apptId,
        scheduledAt,
        createdAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
      await writer.set(db.collection("appointment_user_locks").doc(u.uid), {
        appointmentId: apptId,
        createdAt,
        updatedAt: docData.updatedAt,
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
    await writer.set(db.collection("appointment_queue").doc(apptId), {
      appointmentId: apptId,
      userId: u.uid,
      fullName: u.fullName,
      collegeId: u.college.id,
      department: u.college.name,
      status,
      scheduledAt,
      scheduledTime: timeLabel,
      assignedStaffId: assignedCounselor?.uid ?? null,
      createdAt,
      updatedAt: docData.updatedAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(apptRef.collection("history").doc(`${DEMO_SEED_PREFIX}hist_01`), {
      action: status === "requested" ? "requested" : status,
      status,
      actorId: status === "requested" ? u.uid : (assignedCounselor?.uid ?? superAdminUid),
      createdAt: docData.updatedAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // 25 Walk-in counseling records
  for (let w = 0; w < 25; w++) {
    const u = demoUsers[(w * 7 + 10) % totalStudents];
    const loggedIso = isoDateOffset(anchor, -(3 + w * 2));
    const loggedAt = manilaTimestamp(loggedIso, 11 + (w % 4), 15);
    await writer.set(db.collection("walk_in_imports").doc(`${DEMO_SEED_PREFIX}walkin_${String(w + 1).padStart(2, "0")}`), {
      fullName: u.fullName,
      studentId: u.schoolId,
      department: u.college.name,
      collegeId: u.college.id,
      course: u.course?.name ?? "",
      yearLevel: u.yearLevel,
      academicYearId: schoolYear,
      schoolYear,
      loggedAt,
      status: "active",
      importedBy: superAdminUid,
      createdAt: loggedAt,
      updatedAt: loggedAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // ---------- PHASE F: 60 Student Inquiries + Status Projections + 20 Counselor Threads ----------
  for (let i = 0; i < 60; i++) {
    const u = demoUsers[(i * 4 + 2) % demoUsers.length];
    const svc = INQUIRY_SERVICES[i % INQUIRY_SERVICES.length];
    const inqId = `${DEMO_SEED_PREFIX}inq_${String(i + 1).padStart(3, "0")}`;
    const status = i < 14 ? "pending" : i < 30 ? "in_progress" : "resolved";
    const createdIso = isoDateOffset(anchor, -(1 + Math.floor((i * 55) / 60)));
    const createdAt = manilaTimestamp(createdIso, 10 + (i % 6), 30);
    const assignedCounselor = counselorByCollege.get(u.college.id) ?? primaryCounselor;

    const inqRef = db.collection("inquiries").doc(inqId);
    await writer.set(inqRef, {
      userId: u.uid,
      studentName: u.fullName,
      studentEmail: u.email,
      collegeId: u.college.id,
      department: u.college.name,
      serviceName: svc.service,
      category: svc.category,
      subject: svc.subject,
      message: svc.msg,
      status,
      routingStatus: assignedCounselor ? "routed" : "unassigned",
      assigneeIds: assignedCounselor ? [assignedCounselor.uid] : [],
      monitoringStaffIds: [],
      responseCount: status === "pending" ? 0 : 1,
      createdAt,
      updatedAt: createdAt,
      ...(status === "resolved" ? {resolvedAt: Timestamp.fromMillis(createdAt.toMillis() + 5 * 3600 * 1000)} : {}),
      demoSeed: true,
      demoSeedBatchId: batchId,
    });

    await writer.set(db.collection("inquiry_statuses").doc(inqId), {
      inquiryId: inqId,
      userId: u.uid,
      collegeId: u.college.id,
      serviceName: svc.service,
      category: svc.category,
      status,
      routingStatus: assignedCounselor ? "routed" : "unassigned",
      assigneeIds: assignedCounselor ? [assignedCounselor.uid] : [],
      updatedAt: createdAt,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });

    if (status !== "pending") {
      await writer.set(inqRef.collection("replies").doc(`${DEMO_SEED_PREFIX}reply_01`), {
        message: "Thank you for reaching out to PACC. We have reviewed your inquiry and provided guidance instructions.",
        authorId: assignedCounselor?.uid ?? superAdminUid,
        authorName: assignedCounselor?.name || "PACC Counselor",
        authorRole: assignedCounselor?.role || "counselor",
        createdAt: Timestamp.fromMillis(createdAt.toMillis() + 2 * 3600 * 1000),
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
  }

  for (let t = 0; t < 20; t++) {
    const u = demoUsers[t];
    const ts = manilaTimestamp(isoDateOffset(anchor, -(1 + t)), 14, 0);
    const threadRef = db.collection("counselor_threads").doc(u.uid);
    const msgId = `${DEMO_SEED_PREFIX}cmsg_${String(t + 1).padStart(2, "0")}`;
    await writer.set(threadRef, {
      userId: u.uid,
      collegeId: u.college.id,
      studentName: u.fullName,
      lastStudentMessageAt: ts,
      lastStudentMessageId: msgId,
      updatedAt: ts,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(threadRef.collection("messages").doc(msgId), {
      senderId: u.uid,
      senderRole: "user",
      text: "Good day! I would like to inquire about Counseling Service, specifically Appointment Inquiry. May I ask what information and guidance PACC provides in this area? Thank you!",
      createdAt: ts,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // ---------- PHASE G: MindAid AI, Sleep, Breathing, Daily Analytics & Emotional Context Snapshots ----------
  for (let m = 0; m < 75; m++) {
    const u = demoUsers[(m * 3) % demoUsers.length];
    const convId = `${DEMO_SEED_PREFIX}conv_${String(m + 1).padStart(3, "0")}`;
    const ts = manilaTimestamp(isoDateOffset(anchor, -(m % 30)), 15, m % 60);
    const userMsgId = `${DEMO_SEED_PREFIX}ma_u_${String(m + 1).padStart(3, "0")}`;
    const botMsgId = `${DEMO_SEED_PREFIX}ma_a_${String(m + 1).padStart(3, "0")}`;

    await writer.set(db.collection("mind_aid_messages").doc(userMsgId), {
      id: userMsgId,
      userId: u.uid,
      conversationId: convId,
      sender: "user",
      text: "I have been feeling stressed about upcoming exams and deadlines.",
      status: "sent",
      source: "local",
      confidence: 0.92,
      createdAt: ts,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    await writer.set(db.collection("mind_aid_messages").doc(botMsgId), {
      id: botMsgId,
      userId: u.uid,
      conversationId: convId,
      sender: "assistant",
      text: "Exam pressure can feel heavy. Let's take one slow breath together, break your tasks into small steps, or book a PACC check-in if you'd like extra support.",
      status: "sent",
      source: "dialogflow",
      confidence: 0.91,
      requiresEscalation: false,
      safetyLevel: "safeSupport",
      createdAt: Timestamp.fromMillis(ts.toMillis() + 4000),
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
    if (m < 25) {
      await writer.set(db.collection("mind_aid_feedback").doc(`${DEMO_SEED_PREFIX}ma_fb_${String(m + 1).padStart(2, "0")}`), {
        userId: u.uid,
        messageId: botMsgId,
        helpful: m % 7 !== 0,
        createdAt: Timestamp.fromMillis(ts.toMillis() + 30000),
        demoSeed: true,
        demoSeedBatchId: batchId,
      });
    }
  }

  for (let d = 0; d < 30; d++) {
    const isoDate = isoDateOffset(anchor, -d);
    await writer.set(db.collection("mind_aid_analytics_daily").doc(isoDate), {
      dateKey: isoDate,
      totalMessages: 14 + (d % 18),
      helpfulCount: 9 + (d % 8),
      notHelpfulCount: d % 3,
      safetyEscalationCount: d === 8 || d === 19 ? 1 : 0,
      updatedAt: manilaTimestamp(isoDate, 22, 0),
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  for (let s = 0; s < 120; s++) {
    const u = demoUsers[s % demoUsers.length];
    const wakeIso = isoDateOffset(anchor, -(s % 40) - 1);
    const wakeCompact = compactDateKey(wakeIso);
    const wakeTs = manilaTimestamp(wakeIso, 6, 30);
    const sleepStartTs = Timestamp.fromMillis(wakeTs.toMillis() - (6 + (s % 3)) * 3600 * 1000);
    const attemptTs = Timestamp.fromMillis(sleepStartTs.toMillis() - 25 * 60 * 1000);
    const outOfBedTs = Timestamp.fromMillis(wakeTs.toMillis() + 15 * 60 * 1000);
    await writer.set(db.collection("sleep_entries").doc(`sleep_${u.uid}_${wakeCompact}`), {
      userId: u.uid,
      wakeDateKey: wakeCompact,
      timezone: "Asia/Manila",
      attemptedSleepAt: attemptTs,
      sleepOnsetAt: sleepStartTs,
      finalWakeAt: wakeTs,
      outOfBedAt: outOfBedTs,
      awakeningCount: s % 3 === 0 ? 1 : 0,
      awakeMinutes: s % 3 === 0 ? 15 : 0,
      napCount: s % 4 === 0 ? 1 : 0,
      napMinutes: s % 4 === 0 ? 30 : 0,
      restfulness: 2 + (s % 4),
      daytimeSleepiness: 1 + (s % 4),
      perceivedQuality: 2 + (s % 4),
      contributorTags: s % 2 === 0 ? ["stress", "late_screens"] : ["exercise"],
      concernTags: [],
      createdAt: outOfBedTs,
      clientUpdatedAt: outOfBedTs,
      updatedAt: outOfBedTs,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  for (let b = 0; b < 100; b++) {
    const u = demoUsers[(b * 2) % demoUsers.length];
    const ts = manilaTimestamp(isoDateOffset(anchor, -(b % 45)), 19, b % 60);
    await writer.set(db.collection("breathing_sessions").doc(`${DEMO_SEED_PREFIX}breath_${String(b + 1).padStart(3, "0")}`), {
      userId: u.uid,
      technique: b % 2 === 0 ? "Box Breathing" : "4-7-8 Calm",
      durationSeconds: 180 + (b % 4) * 60,
      completed: true,
      createdAt: ts,
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // Daily analytics rollup (60 days)
  for (let d = 0; d < 60; d++) {
    const isoDate = isoDateOffset(anchor, -d);
    const stat = dailyActivityMap.get(isoDate);
    const activeCount = stat ? stat.users.size : 12 + (d % 20);
    const eventCount = stat ? stat.eventCount + 15 : 35 + (d % 40);
    await writer.set(db.collection("analytics_daily").doc(isoDate), {
      dateKey: isoDate,
      activeUsers: activeCount,
      eventCount,
      updatedAt: manilaTimestamp(isoDate, 23, 0),
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  // 4 Historical Emotional Campus Context Snapshots so AI Brief Memory Comparison lights up immediately
  const snapshotSeeds = [
    {weeksAgo: 8, avg: 3.7, neg: 21.4, dominant: "Okay", elev: 6, watch: 14, single: 22, tags: ["Enrollment / Start of Term"], note: "Early semester orientation and class adjustment."},
    {weeksAgo: 6, avg: 2.9, neg: 42.8, dominant: "Stressed", elev: 19, watch: 28, single: 35, tags: ["Midterm Exams"], note: "Midterm examination period across major colleges."},
    {weeksAgo: 3, avg: 3.6, neg: 24.5, dominant: "Okay", elev: 8, watch: 16, single: 24, tags: ["School Event / Foundation"], note: "Post-midterm recovery and campus foundation activities."},
    {weeksAgo: 1, avg: 2.7, neg: 46.2, dominant: "Stressed", elev: 22, watch: 31, single: 39, tags: ["Thesis / Capstone Deadlines", "Final Exams"], note: "Capstone defenses and pre-finals requirement rush."},
  ];
  for (let i = 0; i < snapshotSeeds.length; i++) {
    const s = snapshotSeeds[i];
    const refIso = isoDateOffset(anchor, -s.weeksAgo * 7);
    const snapId = `${DEMO_SEED_PREFIX}snap_${schoolYear}_all_${compactDateKey(refIso)}`;
    await writer.set(db.collection("emotional_activity_snapshots").doc(snapId), {
      snapshotId: snapId,
      schoolYear,
      scopeKey: "all",
      scopeLabel: "All colleges & departments",
      weekKey: refIso,
      weekLabel: `Week of ${refIso}`,
      totalRecords: 280 + i * 25,
      uniqueParticipants: 135 + i * 12,
      averageMoodLevel: s.avg,
      negativeShare: s.neg,
      dominantMoodLabel: s.dominant,
      elevatedStudentCount: s.elev,
      watchStudentCount: s.watch,
      singleDayNegativeCount: s.single,
      peakStrainDay: "Thu",
      contextTags: s.tags,
      contextNote: s.note,
      updatedAt: manilaTimestamp(refIso, 18, 0).toDate().toISOString(),
      updatedByRole: "admin",
      demoSeed: true,
      demoSeedBatchId: batchId,
    });
  }

  await writer.flush();

  console.log(`\nHeavy-load seed ${dryRun ? "dry-run " : ""}summary (${writer.totalWrites} total writes):`);
  console.log(`  Simulated users: ${demoUsers.length} (240 students, 40 teaching, 20 non-teaching) + 5 unclaimed roster IDs (DEMO-2026-001..005)`);
  console.log(`  Mood logs: ${moodEntriesCount} Mood V2 (moodEntries) + ${legacyMoodsCount} legacy daily (moods) = ${moodEntriesCount + legacyMoodsCount}`);
  console.log(`  Assessments: ${quickCount} quick + ${fullCount} full V4 = ${quickCount + fullCount}`);
  for (const [col, cnt] of [...writer.countsByCollection.entries()].sort((a, b) => a[0].localeCompare(b[0]))) {
    console.log(`    ${col.padEnd(36)} ${cnt}`);
  }
}

async function cmdClearHeavy(db, projectId, {dryRun}) {
  console.log(`\n=== MindMate Clear Heavy-Load Demo Seed (${projectId})${dryRun ? " [DRY RUN]" : ""} ===`);
  const cols = (await db.listCollections()).sort((a, b) => a.id.localeCompare(b.id));
  let totalDeleted = 0;

  for (const col of cols) {
    const action = classifyCollection(col.id);
    if (action === "preserve" || action === "unknown") continue;

    // Query explicitly tagged demoSeed docs first, plus scan IDs matching DEMO_SEED_PREFIX if needed.
    const taggedSnap = await col.where("demoSeed", "==", true).get();
    const toDeleteMap = new Map();
    for (const doc of taggedSnap.docs) toDeleteMap.set(doc.id, doc.ref);

    // Also catch any trigger-created/overwritten docs referencing demo_sim_ records.
    if (
      col.id === "notifications" ||
      col.id === "users" ||
      col.id === "student_roster" ||
      col.id === "user_public_ids" ||
      col.id === "appointment_queue" ||
      col.id === "appointment_slots" ||
      col.id === "appointment_user_locks" ||
      col.id === "inquiry_statuses"
    ) {
      const allSnap = await col
        .select("demoSeed", "userId", "studentId", "announcementId", "postId", "appointmentId", "inquiryId", "threadId", "targetId")
        .get();
      for (const doc of allSnap.docs) {
        const d = doc.data() ?? {};
        if (
          isDemoSeedRecord(doc.id, d) ||
          doc.id.includes(DEMO_SEED_PREFIX) ||
          isDemoSeedRecord(String(d.userId ?? "")) ||
          isDemoSeedRecord(String(d.studentId ?? "")) ||
          isDemoSeedRecord(String(d.announcementId ?? "")) ||
          isDemoSeedRecord(String(d.postId ?? "")) ||
          isDemoSeedRecord(String(d.appointmentId ?? "")) ||
          isDemoSeedRecord(String(d.inquiryId ?? "")) ||
          isDemoSeedRecord(String(d.threadId ?? "")) ||
          isDemoSeedRecord(String(d.targetId ?? ""))
        ) {
          toDeleteMap.set(doc.id, doc.ref);
        }
      }
    }

    if (toDeleteMap.size === 0) continue;
    totalDeleted += toDeleteMap.size;
    console.log(`  [${dryRun ? "WOULD DELETE" : "DELETING"}] ${col.id}: ${toDeleteMap.size} simulated docs`);
    if (!dryRun) {
      const refs = [...toDeleteMap.values()];
      const parentCollectionsWithSubcols = new Set([
        "appointments",
        "users",
        "counselor_threads",
        "secret_chats",
        "user_devices",
        "counselor_inbox_reads",
        "mind_aid_dialogue_state",
        "analytics_daily",
      ]);
      if (parentCollectionsWithSubcols.has(col.id)) {
        await mapWithConcurrency(refs, 16, (ref) => db.recursiveDelete(ref));
      } else {
        for (let i = 0; i < refs.length; i += 400) {
          const batch = db.batch();
          for (const ref of refs.slice(i, i + 400)) batch.delete(ref);
          await batch.commit();
        }
      }
    }
  }

  console.log(`\nClear heavy-load ${dryRun ? "dry-run " : ""}complete. Total simulated top-level docs ${dryRun ? "matched" : "deleted"}: ${totalDeleted}`);
}

async function main() {
  const {command, projectId, dryRun, skipBackup, seed} = parseArgs(process.argv);
  initializeApp({projectId});
  const db = getFirestore();
  const auth = getAuth();
  const storage = getStorage();

  if (command === "status") {
    await cmdStatus(db, auth, storage, projectId);
  } else if (command === "backup") {
    await cmdBackup(db, auth, projectId);
  } else if (command === "reset") {
    await cmdReset(db, auth, storage, projectId, {dryRun, skipBackup});
  } else if (command === "seed-heavy") {
    await cmdSeedHeavy(db, projectId, {dryRun, seed});
  } else if (command === "clear-heavy") {
    await cmdClearHeavy(db, projectId, {dryRun});
  } else {
    throw new Error(`Unknown command "${command}". Expected one of: status, backup, reset, seed-heavy, clear-heavy.`);
  }
}

main().catch((error) => {
  console.error("\n[demo_data_manager] ERROR:", error?.message || error);
  process.exit(1);
});
