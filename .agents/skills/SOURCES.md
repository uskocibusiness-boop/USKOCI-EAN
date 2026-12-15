# Spoljni skillovi u projektu

Jedna kopija svakog skilla stoji u `.agents/skills/` (čita je Codex). `.claude/skills/` sadrži samo simboličke veze na iste fascikle (čita ih Claude Code). USKOČI skillovi (`uskoci-*`) su obrnuto: original u `.claude/skills/`, veza u `.agents/skills/`.

Skillovi su stručna pomoć. Vlasničke odluke, `AGENTS.md`, `CLAUDE.md`, `docs/plan/ROOT_MASTER_KOMANDA.md` i postojeći ugovori sistema imaju prednost. Instalirani su samo Markdown uputi i prateći fajlovi iz izvora; slike su izostavljene, instalacione skripte nisu pokretane, hookovi i MCP konfiguracije nisu preuzeti. Licence: `_licenses/`.

| Skill | Izvor | Commit (datum) | Licenca |
| --- | --- | --- | --- |
| `clarify-code` | [RusticStack/skills](https://github.com/RusticStack/skills) `skills/clarify-code` | `2332223b8640` (2026-12-12) | MIT |
| `eas-app-stores` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/eas-app-stores` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-animation` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-animation` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-data-fetching` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-data-fetching` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-design-system` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-design-system` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-dev-client` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-dev-client` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-native-ui` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-native-ui` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `expo-router` | [expo/skills](https://github.com/expo/skills) `plugins/expo/skills/expo-router` | `6ec5639dbb9c` (2026-12-11) | MIT |
| `gemini-api-dev` | [google-gemini/gemini-skills](https://github.com/google-gemini/gemini-skills) `skills/gemini-api-dev` | `a3dbddf2adb4` (2026-12-15) | Apache-2.0 |
| `prune-dead-code` | [RusticStack/skills](https://github.com/RusticStack/skills) `skills/prune-dead-code` | `2332223b8640` (2026-12-12) | MIT |
| `prune-dependencies` | [RusticStack/skills](https://github.com/RusticStack/skills) `skills/prune-dependencies` | `2332223b8640` (2026-12-12) | MIT |
| `prune-tests` | [RusticStack/skills](https://github.com/RusticStack/skills) `skills/prune-tests` | `2332223b8640` (2026-12-12) | MIT |
| `react-native-best-practices` | [callstackincubator/agent-skills](https://github.com/callstackincubator/agent-skills) `skills/react-native-best-practices` | `59e9d17446a2` (2026-10-08) | MIT |
| `receiving-code-review` | [obra/superpowers](https://github.com/obra/superpowers) `skills/receiving-code-review` | `522986dabe61` (2026-12-11) | MIT |
| `supabase` | [supabase/agent-skills](https://github.com/supabase/agent-skills) `skills/supabase` | `c9be0e931b79` (2026-10-02) | MIT |
| `supabase-postgres-best-practices` | [supabase/agent-skills](https://github.com/supabase/agent-skills) `skills/supabase-postgres-best-practices` | `c9be0e931b79` (2026-10-02) | MIT |
| `systematic-debugging` | [obra/superpowers](https://github.com/obra/superpowers) `skills/systematic-debugging` | `522986dabe61` (2026-12-11) | MIT |
| `vercel-react-best-practices` | [vercel-labs/agent-skills](https://github.com/vercel-labs/agent-skills) `skills/react-best-practices` | `18e8440f8e9e` (2026-12-11) | MIT |
| `vercel-react-native-skills` | [vercel-labs/agent-skills](https://github.com/vercel-labs/agent-skills) `skills/react-native-skills` | `18e8440f8e9e` (2026-12-11) | MIT |
| `verification-before-completion` | [obra/superpowers](https://github.com/obra/superpowers) `skills/verification-before-completion` | `522986dabe61` (2026-12-11) | MIT |

Osvežavanje: ponovo preuzeti isti put iz izvora, pregledati razlike u `SKILL.md` i skriptama, pa ažurirati commit u ovoj tabeli.
