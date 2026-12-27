const day = 24 * 60 * 60 * 1000;
/** Longer than filing can take, so a claim this old belongs to an attempt that died. */
const staleAfter = 2 * 60 * 1000;

export type Claim = "claimed" | "filed" | "busy" | "full";

/** Remembers which report IDs were handled. It never sees what a report says. */
export class Ledger {
  constructor(private readonly db: D1Database) {}

  /** One statement, so requests that arrive together can't both claim an ID or pass the limit. */
  async claim(id: string, dailyLimit: number, now = Date.now()): Promise<Claim> {
    const claimed = await this.db
      .prepare(
        `INSERT INTO reports (id, claimed_at)
         SELECT ?1, ?2
         WHERE (SELECT COUNT(*) FROM reports WHERE claimed_at > ?3 AND id <> ?1) < ?4
         ON CONFLICT (id) DO UPDATE SET claimed_at = ?2
           WHERE filed_at IS NULL AND claimed_at <= ?5
         RETURNING id`,
      )
      .bind(id, now, now - day, dailyLimit, now - staleAfter)
      .first();
    if (claimed) return "claimed";

    const row = await this.db
      .prepare("SELECT filed_at FROM reports WHERE id = ?1")
      .bind(id)
      .first<{ filed_at: number | null }>();
    if (!row) return "full";
    return row.filed_at === null ? "busy" : "filed";
  }

  async markFiled(id: string, now = Date.now()): Promise<void> {
    await this.db.prepare("UPDATE reports SET filed_at = ?2 WHERE id = ?1").bind(id, now).run();
  }
}
