# Vinci Mestre · Etapa 1

Custo de IA desta etapa de R$ 0. A bateria usou uma casa fictícia e respostas simuladas do Supabase. As 50 frases percorreram a interface sem travar e sem gravar lançamentos. A confirmação de gravação, a criação consentida de tag e o Desfazer também foram testados em cenários separados.

“Interações extras” conta os envios de resposta e toques de esclarecimento executados depois da primeira frase. A coluna exclui o toque opcional em Salvar. Nas consultas, zero significa que a resposta, aviso ou atalho apareceu depois do primeiro envio. Todos os valores da tabela são fictícios.

| # | Frase | Pergunta ou ação inicial | Interações extras | Resultado | Gravou lançamento |
| ---: | --- | --- | ---: | --- | --- |
| 1 | mercado 150 hoje | Nenhuma | 0 | R$ 150,00 · Mercado | Não |
| 2 | paguei 180 de luz | Nenhuma | 0 | R$ 180,00 · Luz | Não |
| 3 | ifood 64,90 ontem | Nenhuma | 0 | R$ 64,90 · Ifood | Não |
| 4 | uber 23,50 | Nenhuma | 0 | R$ 23,50 · Uber | Não |
| 5 | farmacia 89,90 no cartão | Nenhuma | 0 | R$ 89,90 · Farmacia | Não |
| 6 | gasolina 200 | Nenhuma | 0 | R$ 200,00 · Gasolina | Não |
| 7 | aluguel 1.800 dia 10 | Nenhuma | 0 | R$ 1.800,00 · Aluguel | Não |
| 8 | internet 119,90 todo mês | Nenhuma | 0 | R$ 119,90 · Internet | Não |
| 9 | netflix 39,90 mensal | Nenhuma | 0 | R$ 39,90 · Netflix | Não |
| 10 | mercdo 85 hoje | Você quis dizer Mercado? | 1 | R$ 85,00 · Mercado | Não |
| 11 | recebi 800 do freela | Nenhuma | 0 | R$ 800,00 · Freela | Não |
| 12 | salário 5.800 caiu hoje | Nenhuma | 0 | R$ 5.800,00 · Salário | Não |
| 13 | vendi o celular por 900 | Nenhuma | 0 | R$ 900,00 · Celular | Não |
| 14 | entrou 250 de pix | Nenhuma | 0 | R$ 250,00 · Pix | Não |
| 15 | gorjeta 120 | Nenhuma | 0 | R$ 120,00 · Gorjeta | Não |
| 16 | parcelei um tênis de 600 em 3x no cartão | Nenhuma | 0 | R$ 600,00 · Tênis | Não |
| 17 | tv 2.400 em 12 vezes | Nenhuma | 0 | R$ 2.400,00 · Tv | Não |
| 18 | academia 99 todo mês | Nenhuma | 0 | R$ 99,00 · Academia | Não |
| 19 | jantar 120 dividido | Nenhuma | 0 | R$ 120,00 · Jantar | Não |
| 20 | mercado 300 metade | Nenhuma | 0 | R$ 300,00 · Mercado | Não |
| 21 | rachar a pizza de 90 | Nenhuma | 0 | R$ 90,00 · Pizza | Não |
| 22 | paguei a conta de água 140 dividido com a casa | Nenhuma | 0 | R$ 140,00 · Conta de água | Não |
| 23 | paguei a luz | Quanto foi? Digite o valor ou complete o lançamento. | 1 | R$ 180,00 · Luz | Não |
| 24 | transferi 200 | Entrou ou saiu? | 1 | R$ 200,00 · Transferência | Não |
| 25 | mercado | Quanto foi? Digite o valor ou complete o lançamento. | 1 | R$ 50,00 · Mercado | Não |
| 26 | 150 | R$ 150,00. Do que foi? | 1 | R$ 150,00 · Mercado | Não |
| 27 | carro 300 | Não encontrei a tag Carro. Quer que eu crie? | 1 | R$ 300,00 · Carro | Não |
| 28 | comprei um negócio de 75 | R$ 75,00. Do que foi? | 1 | R$ 75,00 · Mercado | Não |
| 29 | qual meu saldo | Nenhuma | 0 | R$ 1.185,00 de saldo previsto, se as receitas entrarem e todas as despesas previstas forem pagas. | Não |
| 30 | quanto falta pagar | Nenhuma | 0 | R$ 214,00 em 1 despesa(s) em aberto. | Não |
| 31 | o que vence essa semana | Nenhuma | 0 | R$ 0,00 a vencer em 0 despesa(s). | Não |
| 32 | o que vence hoje | Nenhuma | 0 | R$ 0,00 a vencer em 0 despesa(s). | Não |
| 33 | maiores gastos do mês | Nenhuma | 0 | R$ 331,00 · Lançamento de teste cp · 61% R$ 214,00 · Lançamento de teste cu · 39% | Não |
| 34 | quanto gastei com mercado | Nenhuma | 0 | Em Dezembro 2026, há R$ 0,00 em lançamentos de mercado, incluindo os pendentes. | Não |
| 35 | posso gastar 200 | Nenhuma | 0 | R$ 985,00 de saldo previsto após gastar R$ 200,00. Cabe no previsto. 0 conta(s) ainda a vencer neste mês. | Não |
| 36 | simular 600 em 3 parcelas | Nenhuma | 0 | R$ 985,00 de saldo previsto no primeiro mês. R$ 600,00 em 3 parcelas, começando por R$ 200,00. Confira os meses seguintes. | Não |
| 37 | quanto já paguei esse mês | Nenhuma | 0 | R$ 331,00 em despesas pagas. | Não |
| 38 | como tá a meta | Nenhuma | 0 | Ainda não encontrei metas ativas para mostrar. | Não |
| 39 | fatura do cartão | Nenhuma | 0 | Escolha um cartão para ver a fatura e o vencimento. | Não |
| 40 | mês passado gastei quanto | Nenhuma | 0 | R$ 545,00 em despesas previstas neste mês e R$ 186,00 em Novembro 2026. | Não |
| 41 | não, foi 180 | Nenhuma | 0 | R$ 180,00 · Mercado | Não |
| 42 | troca para o cartão | Nenhuma | 0 | Prévia alterada para o cartão de teste | Não |
| 43 | na verdade é receita | Nenhuma | 0 | Prévia alterada para entrada | Não |
| 44 | muda a categoria para Casa | Nenhuma | 0 | Prévia alterada para categoria Casa | Não |
| 45 | cancela isso | Rascunho pausado. Você pode retomar quando quiser nesta sessão. | 1 | Rascunho pausado e retomado com o mesmo valor | Não |
| 46 | desfaz o último | Pede confirmação para desfazer | 0 | Confirmação exibida e cancelada no corpus | Não |
| 47 | o que tá sem categoria | Nenhuma | 0 | 3 lançamento(s) sem categoria. R$ 1.730,00 · Lançamento de teste ci R$ 331,00 · Lançamento de teste cp R$ 214,00 · Lançamento de teste cu | Não |
| 48 | tem duplicado aí | Nenhuma | 0 | 0 lançamento(s) possivelmente duplicado(s). | Não |
| 49 | quais assinaturas eu tenho | Nenhuma | 0 | Veja as contas, o saldo e as possíveis assinaturas em Atenção e Vigia. | Não |
| 50 | prepara o próximo mês | Nenhuma | 0 | Ainda não faço essa organização pela conversa. Você pode conferir os lançamentos em Mês. | Não |

## Facilidade medida

| Tarefa | Interações depois do envio | Resultado comprovado |
| --- | ---: | --- |
| Mercado com categoria existente | 0 até a prévia | Valor e categoria prontos para revisão |
| Mercado com erro de digitação | 1 até a prévia | Confirmou a sugestão Mercado |
| Transferência sem direção | 1 até a prévia | Escolheu entrada explicitamente |
| Gasto sem valor | 1 até a prévia, com categoria de teste já conhecida | Conservou o texto inicial ao receber o valor |
| Despesa na conversa | 1 toque em Salvar, depois da correção | Uma única gravação simulada, com recibo para desfazer |
| Ver saldo ou simular | 0 | Nenhuma gravação simulada |

## Itens para reauditoria e etapas seguintes

- O corpus passou como teste de navegação e segurança. A simulação ainda calcula apenas o primeiro mês, a consulta de fatura e a de assinaturas direcionam para áreas existentes e o preparo do mês segue fora da conversa.
- A memória usa os lançamentos recentes da própria casa. O histórico de conversa e o rascunho pausado ficam na sessão. Um histórico compartilhado persistente de ações do Vinci ainda não foi entregue.
- A validação física em iPhone e a nota de facilidade dependem da reauditoria. Esta rodada não atribui nota de facilidade.
- IA de servidor, alertas push novos e compartilhamento do Raio-X seguem desligados.
