import { createClient } from "jsr:@supabase/supabase-js@2";

// Cria a conta já confirmada, sem mandar e-mail: o plano grátis do Supabase só manda
// 2 e-mails por hora, e isso travava quem tentava entrar na banca.
// O cadastro é público, então o app chama sem token e a função roda com verify_jwt desligado.
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const admin = createClient(Deno.env.get("SUPABASE_URL") ?? "", Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "", {
  auth: { persistSession: false, autoRefreshToken: false },
});

function responder(corpo: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(corpo), { status, headers: { ...CORS, "Content-Type": "application/json" } });
}

async function cadastrar(req: Request): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  if (req.method !== "POST") return responder({ erro: "metodo" }, 405);
  let dados: { email?: unknown; senha?: unknown } = {};
  try {
    dados = await req.json();
  } catch (_e) {
    return responder({ erro: "pedido_invalido" }, 400);
  }
  const email = String(dados.email ?? "").trim().toLowerCase();
  const senha = String(dados.senha ?? "");
  if (email.length > 254 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return responder({ erro: "email_invalido" }, 400);
  if (senha.length < 6 || senha.length > 72) return responder({ erro: "senha_curta" }, 400);
  const r = await admin.auth.admin.createUser({ email, password: senha, email_confirm: true });
  if (r.error) {
    if (/already|registered|exists/i.test(r.error.message)) return responder({ erro: "ja_existe" }, 409);
    return responder({ erro: r.error.message }, 400);
  }
  return responder({ ok: true }, 200);
}

Deno.serve(cadastrar);
