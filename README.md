# Banco Imobiliário Multiplayer com Supabase

Jogo de tabuleiro multiplayer em tempo real, rodando em hospedagem estática (Vercel, Netlify, GitHub Pages) com backend no Supabase (Postgres + Realtime + Auth).

## 📁 Estrutura do Projeto

```
banco-imobiliario/
├── bi.html              # Jogo completo (HTML + CSS + JS inline)
├── js/
│   ├── config.js        # Constantes do jogo + configuração Supabase (template)
│   ├── config.local.js  # SUAS credenciais (não commitado - ver .gitignore)
│   └── supabase-adapter.js  # Adapter Supabase compatível com mockDB
├── sql/
│   └── 01_schema.sql    # Schema completo: tabelas, RLS, RPCs, Realtime
└── README.md            # Este arquivo
```

## 🚀 Deploy Rápido

### 1. Criar projeto no Supabase
1. Acesse https://supabase.com/dashboard
2. **New Project** → escolha organização, nome, senha do banco, região
3. Aguarde provisionamento (~2 min)

### 2. Executar Schema SQL
No painel do Supabase: **SQL Editor** → **New Query** → cole o conteúdo de `sql/01_schema.sql` → **Run**.

Depois execute `sql/02_game_rpcs.sql`, `sql/03_prison_rules.sql` e `sql/04_profile.sql` no SQL Editor para instalar/atualizar as regras do jogo, da prisão e os campos/fotos de perfil.

> Isso cria: tabelas `profiles` e `rooms`, políticas RLS, funções RPC (`merge_room_data`, `create_room`, `join_room`, `leave_room`, `set_room_config`, `add_local_player`, `start_game`, `restart_game`), trigger `updated_at`, trigger de criação de perfil no cadastro.

### 3. Habilitar Realtime
No painel: **Database** → **Replication** → ative a tabela `rooms` (marque a caixa e salve).

### 4. Configurar Autenticação
**Authentication** → **Providers**:
- ✅ **Email** (para magic link se quiser)
- ✅ **Anonymous** (para "Entrar como convidado")
- **Google** → habilite e configure (ver abaixo)

### 5. Configurar Google OAuth
**No Google Cloud Console** (https://console.cloud.google.com):
1. Novo projeto ou selecione existente
2. **APIs & Services** → **Credentials** → **Create Credentials** → **OAuth Client ID**
   - Application type: **Web application**
   - Name: "Banco Imobiliário"
   - **Authorized JavaScript origins**: adicione `https://SEU-PROJETO.supabase.co`
   - **Authorized redirect URIs**: adicione `https://SEU-PROJETO.supabase.co/auth/v1/callback`
3. Copie **Client ID** e **Client Secret**

**No Supabase Dashboard** → **Authentication** → **Providers** → **Google**:
- Cole Client ID e Client Secret
- Salve

### 6. Configurar o Projeto Local
```bash
cd banco-imobiliario
cp js/config.local.js js/config.local.js  # já existe como template
```

Edite `js/config.local.js` com suas credenciais:
```js
export const SUPABASE_CONFIG = {
    url: 'https://SEU-PROJETO.supabase.co',
    anonKey: 'sua-anon-key-aqui'  // Settings > API > anon public
};
```

### 7. Testar Localmente
```bash
# Qualquer servidor estático
npx serve .
# ou
python3 -m http.server 8080
# ou
php -S localhost:8080
```
Abra `http://localhost:8080/bi.html`

### 8. Deploy em Hospedagem Estática
**Vercel:**
```bash
npx vercel --prod
```
**Netlify:** Arraste a pasta `banco-imobiliario` no painel ou conecte o repo GitHub.
**GitHub Pages:** Settings → Pages → Deploy from branch → `main` / `root`.

> **Importante:** O arquivo `bi.html` deve ser servido na raiz ou o path ajustado nos imports ES modules (`./js/config.js`, `./js/supabase-adapter.js`).

## 🔧 Como Funciona

### Arquitetura
- **Frontend:** `bi.html` único arquivo (~50KB), JS vanilla, CSS 3D, animações de dados/peões
- **Backend:** Supabase Postgres com RLS + Realtime
- **Auth:** Google OAuth + Anonymous (convidado)
- **Sync:** `rooms` table com `version` (optimistic locking) + `merge_room_data` RPC para merge recursivo atômico

### Fluxo de Dados
1. Login → `auth.uid()` = `me` (UUID)
2. `profiles` table guarda `nick` e `is_admin`
3. Sala = linha em `rooms` com `code` (PK), `host`, `data` (JSONB com estado completo), `version`
4. Cliente usa `supabaseDB()` (mesma API do `mockDB`):
   - `DB.doc('rooms/COD').get()/set()/update()/onSnapshot()`
   - `DB.collection('rooms').onSnapshot()` (admin)
5. `update()` chama RPC `merge_room_data` no servidor → merge recursivo, arrays substituem, `null` remove chave, incrementa `version`
6. Realtime `postgres_changes` propaga mudanças para todos os clientes

### Modo Offline
Se `SUPABASE_CONFIG.url` vazio → usa `mockDB()` em memória (localStorage para nick/config). Útil para desenvolvimento sem internet.

## 🎮 Regras do Jogo (resumo)
- Tabuleiro 40 casas (brasileiras), preços ×10 (Leblon R$ 600, Lago Sul R$ 4.000)
- Dinheiro inicial: 10k/15k/25k | Salário: 1k/2k/3k (ao passar no Início)
- Aluguel: dono define slider 50 até `ceil(preço × 0,6 / 50) × 50`, passo 50
- Investir (sua vez): custa `ceil(preço / 20) × 10` → dobra aluguel (casinha/prédio)
- Falência: vende imóveis ao banco por 50%, credor recebe só o que devedor tinha
- Prisão: paga R$ 500 para sair ou cumpre 3 rodadas; Sorte/Revés: 8 cartas
- Max 6 jogadores/sala; jogador local (mesmo aparelho) = chave `L...` com `o` do host

## 🛡️ Segurança (Fase 3 - Próxima)
Atualmente o cliente calcula jogadas localmente. Para anti-cheat:
- Mover `roll_dice`, `buy`, `invest`, `set_rent`, `skip_turn`, `kick` para RPCs Postgres (`security definer`)
- RLS bloqueia `UPDATE` direto em `rooms` (política `USING (false)`)
- Só RPCs escrevem; validações de vez, fase, saldo, versão no servidor
- Frontend vira "thin client": só desenha estado e chama RPCs

## 📝 Variáveis de Ambiente (Produção)
No painel da hospedagem (Vercel/Netlify), adicione:
- `SUPABASE_URL` = `https://SEU-PROJETO.supabase.co`
- `SUPABASE_ANON_KEY` = `sua-anon-key`

E ajuste `js/config.js` para ler de `import.meta.env` ou `window.ENV`.

## 👤 Perfil do jogador
- Abra **Meu perfil** no menu principal.
- É possível alterar apelido, foto (JPG/PNG/WebP até 3 MB), sexo opcional, idade, cidade e descrição.
- As fotos são armazenadas no bucket público `avatars`; cada usuário só pode enviar/substituir arquivos dentro da própria pasta.
- Para ativar os novos campos e o armazenamento de fotos, execute `sql/04_profile.sql` uma vez no Supabase SQL Editor.

## 🐛 Troubleshooting

| Problema | Solução |
|----------|---------|
| "Supabase não configurado" | Preencha `js/config.local.js` |
| Erro CORS no login Google | Confira Authorized origins/redirect URIs no Google Cloud |
| Realtime não atualiza | Habilite tabela `rooms` em Database > Replication |
| "room_not_found" | Código da sala exato (maiúsculas, 4-8 chars A-Z0-9) |
| "version_conflict" | Dois clientes escreveram junto; recarregue a página |
| Perfil não criado | Verifique trigger `on_auth_user_created` em `auth.users` |

## 📄 Licença
MIT - Use livremente para aprender, modificar, jogar com amigos.

### Regra da fiança
A fiança para sair da prisão é igual ao salário configurado na sala: salário de R$ 1.000 gera fiança de R$ 1.000; salário de R$ 2.000 gera fiança de R$ 2.000; salário de R$ 3.000 gera fiança de R$ 3.000. O jogador também pode optar por cumprir três rodadas na prisão.
