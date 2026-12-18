export type Handler = (req: Request) => Response | Promise<Response>;

let captured: Handler | null = null;

/** Guarda o handler do index.ts em vez de abrir porta. */
export function serve(handler: Handler): void {
  captured = handler;
}

export function ndviHandler(): Handler {
  if (!captured) throw new Error("index.ts não registrou o handler");
  return captured;
}
