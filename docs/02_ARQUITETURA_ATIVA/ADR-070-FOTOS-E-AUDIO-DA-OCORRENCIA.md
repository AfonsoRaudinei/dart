# ADR-070 — Fotos e áudio da ocorrência chegam ao produtor vinculado

**Status:** SQL aplicado em 30/11/2026 (`20261130171115`, projeto `pyoejhhkjlrjijiviryq`). Código do app a partir do IPA 364.  
**Data:** 30/11/2026  
**Bounded contexts:** `consultoria/` (envio) · `produtor/` (leitura) · `core/media` · Supabase Storage

## Problema

- A foto nunca saiu do aparelho: a ocorrência leva só o caminho local
  (`photo_path`, `fotos_categorias_json`). Não há bucket de foto de ocorrência.
- O áudio sobe para `occurrence-audio`, mas só o dono pode baixar.
- A consulta do vínculo não pedia dono, foto nem áudio.

## Decisão

1. Bucket privado `occurrence-photos`, chave `{dono}/{ocorrência}/{arquivo}`.
   O nome do arquivo é o mesmo do caminho local, que já é um UUID. Não há
   coluna nova nem migração SQLite.
2. Só o dono grava e apaga. Lê quem é o dono **ou** quem já enxerga a linha em
   `public.occurrences`: a subconsulta da policy passa pela RLS da tabela.
   A regra de compartilhamento continua em um lugar só. O áudio ganha a mesma
   leitura.
3. **Envio:** depois do push, o app envia as fotos das ocorrências próprias que
   ainda não constam no registro local de enviadas. Isso cobre as novas e as
   antigas. Falha de foto não muda `sync_status` nem segura a ocorrência.
4. **Recebimento:** o arquivo vai para o mesmo `documents/media/<arquivo>`, e as
   telas que já existem passam a encontrá-lo. O app baixa no pull, ao abrir o
   detalhe e antes de montar o relatório. Arquivo que já existe não é
   sobrescrito.
5. O acesso ao Storage fica em `core/media/`, porque `produtor/` não pode
   importar `consultoria/`.

## Verificação no servidor (30/11/2026, só leitura)

Papel `authenticated` simulado no banco, sobre os 5 áudios existentes:

- produtor vinculado: vê 3, todos de outra conta e todos com ocorrência que ele
  já enxerga;
- consultor: vê os 5 próprios;
- usuário sem vínculo: não vê áudio, foto nem ocorrência.

As regras de `public.occurrences` não mudaram. A leitura de **foto** não foi
exercitada com arquivo, porque o bucket está vazio; a gravação também não.

## Ordem de entrega

1. Aplicar o SQL em produção, com aprovação (feito).
2. Publicar o app com este código.
3. O aparelho que tem os arquivos precisa atualizar e sincronizar.

App novo sem o SQL: o envio falha, é registrado no log e tenta de novo na
próxima sincronização. Nada se perde. App antigo com o SQL: nada muda.

## Consequências e limites

- Foto apagada do aparelho antes do envio não é recuperada.
- Ocorrência excluída deixa de ser lida pelo vínculo. Os arquivos ficam no
  bucket para o dono; não há limpeza automática.
- Revogar o vínculo impede novos downloads. O que já foi baixado continua no
  aparelho do produtor.
- O registro de enviadas fica no aparelho. Reinstalar faz o app reenviar o que
  ainda existir, com a mesma chave.
