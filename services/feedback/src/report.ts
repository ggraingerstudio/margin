export const kinds = ["bug", "idea", "question"] as const;
export type Kind = (typeof kinds)[number];

export interface Screenshot {
  bytes: Uint8Array<ArrayBuffer>;
  type: "image/png" | "image/jpeg";
}

export interface Report {
  id: string;
  kind: Kind;
  message: string;
  email?: string;
  app: string;
  system: string;
  device: string;
  screenshot?: Screenshot;
}

export class Rejected extends Error {
  constructor(
    readonly status: number,
    readonly code: string,
  ) {
    super(code);
  }
}

export const maxScreenshotBytes = 5 * 1024 * 1024;
/** The screenshot plus room for the text fields and multipart framing. */
export const maxBodyBytes = maxScreenshotBytes + 64 * 1024;

// Linear needs a v4 UUID, because the report ID becomes the issue ID.
const uuidV4 = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

export function parseReport(form: FormData, screenshot?: Screenshot): Report {
  const id = text(form, "id", 36).toLowerCase();
  if (!uuidV4.test(id)) throw new Rejected(400, "bad_id");

  const kind = text(form, "kind", 16) as Kind;
  if (!kinds.includes(kind)) throw new Rejected(400, "bad_kind");

  const email = text(form, "email", 254, true);
  if (email && !/^[^\s@]+@[^\s@]+$/.test(email)) throw new Rejected(400, "bad_email");

  return {
    id,
    kind,
    message: text(form, "message", 5000),
    email: email || undefined,
    app: text(form, "app", 80),
    system: text(form, "system", 80),
    device: text(form, "device", 120),
    screenshot,
  };
}

export async function readScreenshot(form: FormData): Promise<Screenshot | undefined> {
  const file = form.get("screenshot");
  if (file === null) return undefined;
  if (typeof file === "string") throw new Rejected(400, "bad_screenshot");
  if (file.size > maxScreenshotBytes) throw new Rejected(413, "too_large");

  const bytes = new Uint8Array(await file.arrayBuffer());
  const type = imageType(bytes);
  if (!type) throw new Rejected(415, "bad_screenshot");
  return { bytes, type };
}

/** Goes by the file's own bytes, because the sender chooses the declared type. */
function imageType(bytes: Uint8Array): Screenshot["type"] | undefined {
  const startsWith = (...magic: number[]) => magic.every((byte, i) => bytes[i] === byte);
  if (startsWith(0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a)) return "image/png";
  if (startsWith(0xff, 0xd8, 0xff)) return "image/jpeg";
  return undefined;
}

function text(form: FormData, name: string, maxLength: number, optional = false): string {
  const value = form.get(name);
  if (value === null && optional) return "";
  if (typeof value !== "string") throw new Rejected(400, `bad_${name}`);
  const trimmed = value.trim();
  if ((!trimmed && !optional) || trimmed.length > maxLength) throw new Rejected(400, `bad_${name}`);
  return trimmed;
}
