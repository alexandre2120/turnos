<p align="center"><img src="docs/icon.png" width="128" alt="Turnos icon"></p>

<h1 align="center">Turnos</h1>

<p align="center">Run several Claude Desktop and Claude Code accounts at the same time on your Mac.<br>
<a href="#português">Português</a> below.</p>

<p align="center"><img src="docs/profiles-en.png" width="560" alt="Turnos profiles window"></p>

## What it does

* **Profiles.** Each profile (a name and a colour) opens the official Claude Desktop app with its own data folder (`--user-data-dir`). Sign-in, chats and settings stay separate, and every profile can run at the same time. The **Main** profile is your normal Claude, with the data you already have. Claude itself is never patched, re-signed or wrapped.
* **Sign-in goes to the right profile.** The browser returns the Claude sign-in through a `claude://` link, and macOS always hands that link to the first Claude that is running. Turnos takes over the `claude://` scheme and passes each link, by an Apple Event addressed to the process, to the Claude you used last. Turn it off in the menu (*Send sign-in to the active profile*); turning it off, or quitting Turnos from its menu, gives the scheme back to Claude.
* **Menu bar.** Every profile with a dot in its colour and a check mark when it is open, side-by-side layouts, profile management and *Open at login*.
* **Keyboard shortcuts.** ⌃⌘1 to ⌃⌘9 open the profile in that position, or bring it to the front. No permissions needed.
* **Dock icons.** *Manage profiles… › ⋯ › Add to Dock* creates a small app in `~/Applications/Turnos/` with a coloured icon and pins it to the Dock. (The Claude window itself keeps the Claude icon.)
* **Side by side.** Columns, grid, or the first profile at two thirds, for all open profiles. Needs the Accessibility permission (System Settings › Privacy & Security › Accessibility, called *System & App Protection Override* on recent macOS). Turnos shows a button that opens that pane.
* **Claude Code per profile.** `turnos-code <profile> [claude arguments]` starts `claude` with that profile's `CLAUDE_CONFIG_DIR`, so each profile keeps its own Claude Code sign-in. Skills, agents, commands, plugins, `settings.json`, `CLAUDE.md` and `keybindings.json` are shared with `~/.claude` through symbolic links, and the MCP servers in `~/.claude.json` are copied in on every start. Your account login is never copied. A profile's Claude Desktop also starts with that `CLAUDE_CONFIG_DIR`.
* **English and Portuguese.** The interface follows the Mac's language. To force one: `defaults write io.github.alexandre2120.turnos AppleLanguages -array pt-PT` (or `en`).

## Requirements

* macOS 14 or later, Apple Silicon or Intel
* Claude Desktop, installed with Anthropic's official installer
* Xcode Command Line Tools to build (`xcode-select --install`)
* Optional: [Claude Code](https://docs.anthropic.com/en/docs/claude-code) for `turnos-code`

## Install

```bash
git clone https://github.com/alexandre2120/turnos.git
cd turnos
./construir.sh
```

The script builds a universal app, signs it locally (ad hoc), installs it in `/Applications/Turnos.app` (or `~/Applications` if `/Applications` is not writable), installs `turnos-code` in `~/.local/bin` and opens it. Turnos lives in the menu bar and registers itself to open at login. Make sure `~/.local/bin` is on your `PATH` to use `turnos-code`.

To update: `git pull && ./construir.sh`.

## Use

1. Menu bar icon › **Manage profiles…** › type a name › **Create**.
2. **Open** the profile and sign in. Finish the sign-in in the browser without switching to another Claude in between.
3. Switch with the menu, ⌃⌘1–9 or the Dock icons.
4. In a terminal: `turnos-code --list`, then `turnos-code work` (any `claude` arguments work after the profile name).

## Where things live

| What | Where |
|---|---|
| App | `/Applications/Turnos.app` |
| Command | `~/.local/bin/turnos-code` |
| Profile list | `~/Library/Application Support/Turnos/perfis.json` |
| Profile data | `~/Library/Application Support/Turnos/Perfis/<id>/{desktop,code}` |
| Dock shortcuts | `~/Applications/Turnos/<Name>.app` |
| URL scheme | `turnos://abrir/<id>`, `turnos://gestor`, `turnos://atalho/<id>`, `turnos://lado/{colunas,grelha,dois-tercos}` |

Removing a profile removes it from the list and deletes its Dock shortcut. **Its data folder is kept**, so delete it yourself if you want it gone.

## Known limits

* MCP servers that sign in with OAuth in Claude Code are not shared between profiles (the token lives in each folder's Keychain item). Sign in once per profile.
* Connectors added on claude.ai belong to the account; connect them in each one.
* Because the app is signed ad hoc, macOS may ask for the Accessibility permission again after each rebuild.
* Quit Turnos from its menu before deleting it, so `claude://` goes back to Claude. If sign-in links stop opening Claude afterwards, reinstall Claude Desktop from Anthropic's installer.

## Uninstall

Quit Turnos from its menu (this gives `claude://` back to Claude), then:

```bash
rm -rf /Applications/Turnos.app ~/Applications/Turnos.app ~/Applications/Turnos ~/.local/bin/turnos-code
rm -rf ~/Library/Application\ Support/Turnos   # deletes every profile's data
```

## Disclaimer

Turnos is an independent project. It is not affiliated with, endorsed by or sponsored by Anthropic. Claude is a trademark of Anthropic. Each account keeps its own plan and usage limits; follow Anthropic's terms for the accounts you use.

## License

[MIT](LICENSE)

---

## Português

Corre várias contas do Claude Desktop e do Claude Code ao mesmo tempo no Mac.

### O que faz

* **Perfis.** Cada perfil (nome e cor) abre o Claude Desktop oficial com pasta de dados própria (`--user-data-dir`). Sessão, conversas e definições ficam separadas e os perfis correm em simultâneo. O perfil **Principal** é o teu Claude de sempre. O Claude nunca é alterado nem reassinado.
* **O login vai para o perfil certo.** O navegador devolve o login num link `claude://` e o macOS entrega-o sempre ao primeiro Claude aberto. O Turnos fica dono do esquema `claude://` e reenvia cada link, por Apple Event dirigido ao processo, para o último Claude que usaste. Desliga-se no menu (*Levar o login ao perfil ativo*); ao desligar, ou ao sair do Turnos pelo menu, o esquema volta para o Claude.
* **Barra de menus**, **atalhos ⌃⌘1 a ⌃⌘9**, **ícones coloridos na Dock** e **janelas lado a lado** (colunas, grelha ou o primeiro a 2/3; precisa de Acessibilidade, que nas versões recentes do macOS se chama *System & App Protection Override*; o Turnos tem um botão que abre esse painel).
* **Claude Code por perfil.** `turnos-code <perfil> [argumentos do claude]` arranca o `claude` com o `CLAUDE_CONFIG_DIR` do perfil, com sessão própria. Partilha com `~/.claude` as skills, agentes, comandos, plugins, `settings.json`, `CLAUDE.md` e `keybindings.json`, e copia os servidores MCP de `~/.claude.json`. A sessão da conta nunca é copiada.
* **Inglês e português**, conforme a língua do Mac. Para fixar uma: `defaults write io.github.alexandre2120.turnos AppleLanguages -array pt-PT`.

### Instalar

```bash
git clone https://github.com/alexandre2120/turnos.git
cd turnos
./construir.sh
```

Precisa de macOS 14 ou mais recente, do Claude Desktop oficial e das Command Line Tools do Xcode. O script compila, assina localmente, instala em `/Applications/Turnos.app` e o comando em `~/.local/bin`, e abre a app na barra de menus.

### Usar

1. Ícone na barra de menus › **Gerir perfis…** › nome › **Criar**.
2. **Abrir** o perfil e entrar na conta. Termina o login no navegador sem mudares para outro Claude pelo meio.
3. Troca pelo menu, por ⌃⌘1–9 ou pelos ícones na Dock.
4. No terminal: `turnos-code --list` e `turnos-code trabalho`.

Remover um perfil tira-o da lista e apaga o atalho na Dock; **a pasta de dados fica**.

### Limites

Ligações MCP com OAuth no Claude Code e conectores do claude.ai ligam-se em cada perfil. Com assinatura local, o macOS pode voltar a pedir a Acessibilidade depois de cada compilação.

### Aviso

Projeto independente, sem ligação à Anthropic. Claude é uma marca da Anthropic. Licença [MIT](LICENSE).
