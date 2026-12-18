export const plan = { ouro: false };

// deno-lint-ignore no-explicit-any
export type SupabaseClient = any;

/** Só o que o ndvi-fetch usa: auth.getUser e a leitura de user_plans. */
// deno-lint-ignore no-explicit-any
export function createClient(..._args: any[]): any {
  const query = {
    select: () => query,
    eq: () => query,
    gt: () => query,
    limit: () =>
      Promise.resolve({ data: plan.ouro ? [{ id: "p1" }] : [], error: null }),
  };
  return {
    auth: { getUser: () => Promise.resolve({ data: { user: { id: "u1" } } }) },
    from: () => query,
  };
}
