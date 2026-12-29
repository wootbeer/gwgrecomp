// A stand-in for Cloudflare D1 over Node's built-in SQLite, enough for the
// tests: prepare().bind().first() / .all() / .run(), and batch() in one
// transaction, like D1's.
import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";

class Statement {
  constructor(db, sql, params = []) {
    this.db = db;
    this.sql = sql;
    this.params = params;
  }
  bind(...params) {
    if (params.length > 100) throw new Error("D1: too many bound values");
    return new Statement(this.db, this.sql, params);
  }
  // D1 numbers ?1 ?2... and also takes plain ?; node:sqlite wants an array
  // in order for both.
  values() {
    return this.params.map((v) => (typeof v === "boolean" ? Number(v) : v));
  }
  async first() {
    return this.db.prepare(this.sql).get(...this.values()) ?? null;
  }
  async all() {
    return { results: this.db.prepare(this.sql).all(...this.values()), success: true };
  }
  async run() {
    const info = this.db.prepare(this.sql).run(...this.values());
    return { success: true, meta: { changes: Number(info.changes) } };
  }
  runSync() {
    return this.db.prepare(this.sql).run(...this.values());
  }
}

export class D1 {
  constructor(schemaFile) {
    this.db = new DatabaseSync(":memory:");
    this.db.exec(readFileSync(schemaFile, "utf8"));
  }
  prepare(sql) {
    return new Statement(this.db, sql);
  }
  async batch(statements) {
    if (statements.length > 50) throw new Error("D1: too many queries");
    this.db.exec("BEGIN");
    try {
      const out = statements.map((s) => s.runSync());
      this.db.exec("COMMIT");
      return out.map(() => ({ success: true }));
    } catch (err) {
      this.db.exec("ROLLBACK");
      throw err;
    }
  }
}
