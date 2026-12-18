# ADR-079 — Cadastro compartilhado vira cadastro do consultor que recebe

**Status:** Aceito  
**Data:** 17/12/2026  
**Bounded contexts:** `consultoria/` (gravação) · `produtor/` (leitura do vínculo) · `lib/ui/` (lista, ficha, mapa)

## Problema

ADR-071 deixava o cliente compartilhado fora da tabela `clients` de quem
recebe. A ficha era reduzida e o mapa usava cópia `vinc_`. O consultor que
aceitava o convite não editava o cadastro como se fosse dele.

## Decisão

1. Só quando quem aceita é consultor. Produtor segue o fluxo atual.
2. No aceite e na carga de vínculos ativos, o app copia o cadastro para o
   SQLite de quem recebe, com `user_id` dessa conta, ids novos e
   `sync_status` pendente. A mesma origem não duplica cliente.
3. Copia nome, contatos, documento, foto, observações e dados da
   propriedade. Não copia `perfil_*`.
4. Checkboxes do convite continuam: fazendas, talhões/mapa, ocorrências,
   relatórios. Talhões liberados viram desenhos próprios, sem cópia `vinc_`.
   Cópia de talhão passa pelo contrato do drawing.
5. A ficha abre em `ClientDetailScreen`. Aviso vermelho: "Dados
   compartilhados por {nome}." Sem nome: "Dados compartilhados."
6. Quem recebe edita na própria conta. O original do dono não muda.
7. Sair do vínculo: o cadastro copiado permanece e o aviso some.
8. Schema SQLite v63 guarda a origem. Função
   `get_shared_consultant_cadastro` devolve o cadastro sem `perfil_*`.
   `clients_select_linked_producer` permanece.

## Consequências

- `ISharedConsultantCadastroWriter` em `core/contracts/`. Consultoria
  implementa. Produtor lê o remoto e chama o contrato.
- Relatórios copiados entram na tabela local que o módulo Relatórios lista.
- Ocorrências só entram se o convite e o plano atual liberarem a leitura.
