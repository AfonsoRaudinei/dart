# ADR-071 — Cliente compartilhado entre consultores

**Status:** SQL aplicado em 30/11/2026 (`20261130230932`, projeto `pyoejhhkjlrjijiviryq`). Código do app a partir do IPA 365.  
**Data:** 30/11/2026  
**Bounded contexts:** `produtor/` (leitura do vínculo) · `lib/ui/` (lista, ficha, mapa)

## Problema

O código do convite já podia ser aceito por outro consultor, mas ele só via o
contorno dos talhões: a cópia operável do mapa era criada apenas para produtor.
O cliente também não aparecia na lista Clientes.

## Decisões do dono do produto

1. Mesmo comportamento do produtor: vê o que foi liberado e usa as ferramentas
   numa cópia no aparelho. O original do dono não muda.
2. Recebe a **identificação**: nome, contatos, cidade, UF e CPF ou CNPJ.
   Observações e perfil de atendimento ficam com o dono.
3. O cliente aparece na lista **Clientes**, com a etiqueta "Compartilhado" e o
   nome de quem compartilhou.

## Como

- A cópia `vinc_` passa a ser criada para qualquer conta com vínculo. Ela já
  ficava fora do envio, da cota (ADR-066) e da soma de área.
- A lista e a ficha ficam em `lib/ui/components/shared_clients/`. Não há rota
  nova, nem import de `consultoria/` para `produtor/`.
- O cliente compartilhado **não** é gravado na tabela local `clients`. Assim não
  entra no sync, na edição ou na exclusão de cadastro do consultor que recebe.
- `get_shared_client_for_consultant` devolve documento e nome do dono. Sem a
  função, o app mostra contato e a etiqueta sem nome.
- O cadastro de cliente não tem rua nem número: o endereço é cidade e UF.

## Verificação no servidor (30/11/2026)

Papel `authenticated` simulado no banco, sem ler valores:

- consultor vinculado, cliente do vínculo: 1 linha, com documento e nome do dono;
- mesmo consultor, outro cliente do dono: nada;
- produtor vinculado, o próprio dono e usuário sem vínculo: nada;
- `anon` não executa; a função não devolve observações nem perfil.

## Limites

- Ocorrências (revisto em 05/12/2026): quem compartilha precisa de Bronze ou
  maior. O consultor que recebe não precisa de plano; o produtor continua
  precisando. A regra fica só no servidor (`20261205230000`, **ainda não
  aplicada em produção**). Como o papel passou a decidir plano, a mesma
  migration impede o app de trocar `perfis.role` ou apagar o próprio perfil.
  Quem cria uma conta nova já como consultor também fica sem a exigência.
- Ocorrência sem cliente informado não chega a quem recebe: `field_id` é só
  local.
- O consultor que recebe não cria registros no cliente do dono.
- Quem recebeu pode sair da lista (`leave_producer_client_link`). Isso revoga
  só o vínculo desta conta e apaga a cópia `vinc_` neste aparelho. O cadastro
  do dono permanece. O nome do produtor fica no cache local do vínculo
  (SQLite v61, `identity_json`) para não sumir quando a leitura das áreas falha.
- A policy antiga `clients_select_linked_producer` ainda libera a linha inteira
  (fase 2 da ADR-069, pendente). Enquanto ela existir, observações e perfil
  não aparecem no app, mas não estão fechados no servidor.
- Quem recebe o vínculo (produtor ou outro consultor) ganha um aviso local na
  próxima sincronização quando chega ocorrência nova de outra conta. A primeira
  sincronização depois desta entrega não avisa o histórico.
- Com o app fechado, o iOS recebe o mesmo texto por push remoto (`pin-push`),
  só para pin novo. O aparelho grava o token em `user_push_devices` depois que
  a permissão de notificação já existe. Sem a chave APNs no servidor, o envio
  não sai e o aviso local continua. Android segue só no aviso local.
