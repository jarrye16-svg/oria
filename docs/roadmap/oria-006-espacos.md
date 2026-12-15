# ORIA-006 · Múltiplos espaços financeiros

A branch anterior de seleção de casas já é ancestral da baseline. `houses` guarda os espaços e `house_members` guarda a associação muitos para muitos. O `AuthGate` recupera a última casa da conta, valida se ela consta da lista retornada pelo servidor e cria um `ShellScreen` novo a cada troca de casa.

O Preview fictício exercita o mesmo seletor com um espaço pessoal, uma família e uma viagem. As consultas simuladas separam lançamentos, categorias, cartões e metas por espaço. A versão local permite consultar esses dados e bloqueia gravações.

## Próxima implementação da ORIA-006

- Ampliar a associação existente com os seis papéis, preservando a compatibilidade com `admin` e `member`. Vincular a autoridade do proprietário a `houses.owner_id` e verificar, no servidor, o papel da associação ativa antes de autorizar uma ação.
- Revisar as escritas diretas, as funções de convite, transferência e revogação e as rotas privilegiadas. A RLS, as funções e o histórico devem responder ao mesmo conjunto de permissões.
- Validar com pelo menos três contas no banco isolado. Incluir uma conta com papéis diferentes em dois espaços, uma revogação e consultas e mutações cruzadas nos recursos do plano. Os testes locais do seletor não verificam RLS.

Sem migração aplicada nesta etapa. As alterações de banco e os testes de isolamento integrado aguardam o projeto de homologação.
