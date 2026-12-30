import { createClient } from "npm:@supabase/supabase-js@2";
import { JWT } from "npm:google-auth-library@9";

const env = (n: string) => Deno.env.get(n)!;
const db = createClient(env("SUPABASE_URL"), JSON.parse(env("SUPABASE_SECRET_KEYS")).default);
const conta = JSON.parse(env("GOOGLE_SERVICE_ACCOUNT"));
const google = new JWT({ email: conta.client_email, key: conta.private_key, scopes: ["https://www.googleapis.com/auth/drive"] });

Deno.serve(async (req) => {
  if (req.headers.get("x-segredo") !== env("WEBHOOK_SECRET")) return new Response("negado", { status: 401 });
  const ev = await req.json();
  const apagado = ev.type === "DELETE";
  let linha = ev.old_record;
  if (!apagado) {
    // lê o estado atual, para não agir sobre um evento atrasado
    const { data } = await db.from("acessos").select().eq("id", ev.record.id).maybeSingle();
    if (!data) return new Response("ok");
    linha = data;
  }
  const liberar = !apagado && linha.aprovado;
  if (liberar === Boolean(linha.permission_id)) return new Response("nada a fazer");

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
    return new Response("ok");
  } catch (e) {
    console.error(e);
    // grava só se mudou, para o webhook não entrar em repetição
    const msg = String((e as Error).message).slice(0, 300);
    if (!apagado && linha.erro !== msg) await db.from("acessos").update({ erro: msg }).eq("id", linha.id);
    return new Response("erro", { status: 500 });
  }
});
