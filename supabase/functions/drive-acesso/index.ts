import { createClient } from "npm:@supabase/supabase-js@2";
import { JWT } from "npm:google-auth-library@9";

const env = (n: string) => Deno.env.get(n)!;
const chaveSecreta = (() => {
  const legada = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (legada) return legada;
  const bruta = Deno.env.get("SUPABASE_SECRET_KEYS") || "";
  try { return JSON.parse(bruta).default || bruta; } catch { return bruta; }
})();
const db = createClient(env("SUPABASE_URL"), chaveSecreta);
const conta = JSON.parse(env("GOOGLE_SERVICE_ACCOUNT"));
const google = new JWT({ email: conta.client_email, key: conta.private_key, scopes: ["https://www.googleapis.com/auth/drive"] });

// Libera/revoga no Drive conforme a linha de acessos.
// Só libera se aprovado=true (só vira true ao resgatar um código válido).
async function processar(linha: any, apagado = false) {
  const liberar = !apagado && linha.aprovado;
  if (liberar === Boolean(linha.permission_id)) return "nada a fazer";
  try {
    const { data: pasta, error } = await db.from("pastas").select("folder_id").eq("concurso", linha.concurso).single();
    if (error) throw error;
    const base = `https://www.googleapis.com/drive/v3/files/${pasta.folder_id}/permissions`;
    let permissionId: string | null = null;
    if (liberar) {
      const r = await google.request<{ id: string }>({
        url: `${base}?sendNotificationEmail=false`, method: "POST",
        data: { type: "user", role: "reader", emailAddress: linha.email },
      });
      permissionId = r.data.id;
    } else {
      await google.request({ url: `${base}/${linha.permission_id}`, method: "DELETE" })
        .catch((e) => { if (e.response?.status !== 404) throw e; });
    }
    if (!apagado) await db.from("acessos").update({ permission_id: permissionId, sincronizado: liberar, erro: null }).eq("id", linha.id);
    return "ok";
  } catch (e) {
    console.error(e);
    const msg = String((e as Error).message).slice(0, 300);
    if (!apagado && linha.erro !== msg) await db.from("acessos").update({ erro: msg }).eq("id", linha.id);
    return "erro";
  }
}

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-segredo",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  // Caminho 1: webhook do banco (header secreto)
  if (req.headers.get("x-segredo") === env("WEBHOOK_SECRET")) {
    const ev = await req.json();
    if (ev.type === "DELETE") return new Response(await processar(ev.old_record, true));
    const { data } = await db.from("acessos").select().eq("id", ev.record.id).maybeSingle();
    if (!data) return new Response("ok");
    return new Response(await processar(data));
  }
  // Caminho 2: o próprio usuário logado pedindo a liberação na hora,
  // logo após ativar o código (sem esperar o webhook).
  const token = (req.headers.get("authorization") || "").replace(/^Bearer\s+/i, "");
  if (!token) return new Response("negado", { status: 401 });
  const { data: auth, error } = await db.auth.getUser(token);
  const email = auth?.user?.email?.toLowerCase();
  if (error || !email) return new Response("negado", { status: 401 });
  const { data: linhas } = await db.from("acessos").select().eq("email", email);
  for (const linha of linhas || []) await processar(linha);
  const { data: depois } = await db.from("acessos").select("aprovado,sincronizado,nivel").eq("email", email);
  return Response.json(depois || [], { headers: cors });
});
