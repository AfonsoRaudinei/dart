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

## Qualidade obrigatória

- `user_id` vem da sessão. Saída acima do saldo é rejeitada no domínio.
- Testes esperados: `test/modules/estoque/`.
- Rodar `flutter analyze lib/modules/estoque/` e `./tool/arch_check.sh`.
