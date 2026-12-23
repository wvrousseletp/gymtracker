# Regras do Projeto GymTracker

- **Sempre incrementar o build number (ex: `2.1.0+66`) em `pubspec.yaml` antes de fazer `git commit` e `git push`** que ativem o pipeline de deploy para o TestFlight/App Store.
- O App Store Connect rejeita compilações com a mesma versão e build code duplicados (`ENTITY_ERROR.ATTRIBUTE.INVALID.DUPLICATE`). Portanto, certifique-se de obter/incrementar esse número a cada nova alteração.
- **NUNCA revogar (`match_nuke`) nem criar novos certificados de distribuição Apple.** Sempre usar `match(readonly: true)` reaproveitando o certificado de distribuição já existente no repositório `gymtracker-certs` (em qualquer app).

## Regras de Interação (válidas para todos os projetos)

- **Sempre enviar o plano antes de executar qualquer alteração e aguardar autorização explícita**, mesmo quando o usuário não pedir um plano. Só deixar de seguir essa regra quando o usuário mandar parar.
- **Explicar o plano sempre em termos práticos (comportamento para quem usa o app)**, sem termos de código (nomes de funções, variáveis, classes ou arquivos técnicos).
- **Sempre que enviar para o TestFlight, monitorar o pipeline até concluir** para confirmar que deu tudo certo e verificar se é necessária alguma correção.

