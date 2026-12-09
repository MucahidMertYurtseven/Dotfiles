# OpenCode taşınabilir config

Buradaki dosyalar `bootstrap-arch.sh` tarafından sembolik linklenir:

- `opencode.jsonc` -> `~/.config/opencode/opencode.jsonc`
- `cli.json`      -> `~/.config/opencode/cli.json`
- `../.local/state/opencode/model.json`, `kv.json` -> `~/.local/state/opencode/`

**Taşınmayanlar (bilinçli):**

- `~/.local/share/opencode/opencode.db` — oturum geçmişi + giriş bilgileri (325 MB).
- `~/.config/opencode/service.json`, `~/.local/state/opencode/service.json` — servis parolası.
- `node_modules/`, `package.json` — kullanılmayan plugin artığı.

Giriş yeni makinede yapılır: `opencode auth login`
Aynı hesapla giriş yapınca abonelik/üyelik oradan devam eder; iki ayrı hesap
tek hesapta "birleştirilemez". Oturum geçmişi de gerekiyorsa servis kapalıyken
`opencode.db` USB ile kopyalanabilir.
