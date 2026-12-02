# AGENTS.md — estoque

## Bounded context

`estoque/` registra insumos do produtor: item, entrada, saída e saldo.
ADR-067. O saldo fica neste módulo.

## Contratos e dependências

- Pode usar serviços neutros de `core/` (database, sessão, sync, sheet).
- Não expõe contrato em `core/contracts/`.
- Não depende de outro módulo de domínio.

## Proibido

- Importar outro `modules/`.
- Ser importado por outro `modules/`.
- Gravar fazenda, cidade ou cliente no item.
- Hard delete de item ou movimento.
- Reusar Carteira, Marketing Case ou dose de ocorrência.
- Travar categoria ou unidade numa lista fechada.

## Categoria e unidade dinâmicas

Categoria é o campo `tipo`. Unidade é o campo `unidade`. Os dois são texto
livre. Herbicida, Fungicida, Inseticida, Fertilizante e L, kg, un são só
sementes de partida em `EstoqueCatalogo`.

Se o nome ainda não existe, a ficha oferece "Outra". O valor nasce ao salvar
o produto e volta na lista de sugestões do produtor. Não criar tabela, enum
nem migration só para uma categoria ou unidade nova.

## Modelo da lista — sanfona

A lista agrupa por categoria. Cada grupo é um card que abre e fecha.

- Fechado: o nome da categoria e uma linha por produto, `nome · saldo`.
  Saldo zero aparece como "acabou". Validade vencida acrescenta "vencido".
  Toque na linha abre o lançamento, sem abrir o grupo.
- Aberto: os produtos do grupo, com entrada, saída, edição e remoção, e a
  ação "Adicionar produto" já com a categoria preenchida.
- Fora dos grupos, no fim da lista: "Adicionar produto". Abre a ficha direto.
  Nome, categoria e unidade bastam. Quantidade inicial é opcional e vira uma
  entrada de hoje, na mesma gravação do produto. Dose, indicação, valor,
  validade e observação ficam em "Mais detalhes".

O card não leva fazenda, safra nem cliente. Não copiar ícone, selo ou cópia
de outro aplicativo. Editar e remover continuam dentro do grupo aberto.
O lançamento também abre pela linha fechada.

## Qualidade obrigatória

- `user_id` vem da sessão. Saída acima do saldo é rejeitada no domínio.
- Testes esperados: `test/modules/estoque/`.
- Rodar `flutter analyze lib/modules/estoque/` e `./tool/arch_check.sh`.
