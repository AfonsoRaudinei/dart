# ADR-086 — Visualizações dos cases

**Data:** 29/12/2026  
**Status:** APROVADO  
**Módulos:** `marketing/`, Supabase (`marketing_case_views`)

## Contexto

Quem publica um case não sabe se alguém abriu a ficha. O pino aparece no mapa
para muita gente sem que ninguém leia o conteúdo.

## Decisão

1. **O que conta** — abrir a ficha `MarketingCaseSheet`, no mapa público ou no
   privado. Ver o pino no mapa não conta. Só case publicado, ativo e não
   apagado.
2. **Pessoas, não aberturas** — uma linha por conta em cada case; reabrir só
   atualiza a data. Sem login, uma linha por aparelho.
3. **Aparelho** — UUID aleatório em `SharedPreferences`
   (`marketing_case_views_device_id_v1`). Não usa identificador do hardware.
4. **Absorção** — se o aparelho abriu sem login e depois abre o mesmo case
   logado, a linha anônima é apagada e a identificada herda a primeira data.
   Aparelho que já tem linha identificada no case não gera anônima.
5. **Autor** — não entra na contagem. A linha dele é gravada só para o próprio
   aparelho não virar "não identificado" depois do logout.
6. **Quem vê** — só o autor (`marketing_cases.user_id`): total, nome e data de
   quem tem conta, e "Não identificados: N". Nunca e-mail nem telefone.
   `perfis.name` pode guardar o e-mail, então nome com `@` é descartado no
   servidor e de novo no app.
7. **Acesso** — tabela com RLS e sem policy. Leitura e escrita só pelas funções
   `register_marketing_case_view` (anônimo e logado) e
   `get_marketing_case_audience` (logado; `null` para quem não é o autor).
   Anônimo só registra em case Ouro liberado e dentro da janela pública.
   Logado não autor exige `liberado_em`.
8. **Só online** — sem SQLite, sem fila e sem mudança de schema local. Abertura
   offline não é contada.
9. **Falha** — sem rede, sem a migration ou sem Supabase, a ficha abre igual e a
   seção de visualizações fica escondida.
10. **Retenção** — linha identificada sai junto com a conta; anônima permanece
    enquanto o case existir. Apagar o case de verdade leva as linhas (cascade);
    o soft delete mantém.

## Limites conhecidos

- O número é uma indicação, não auditoria: quem chama a função com UUIDs
  inventados infla "Não identificados".
- A função de registro confere `liberado_em`, não o metal nem o vínculo, para
  quem está logado.
- Reinstalar o app gera um aparelho novo.
- Só o último aparelho de cada conta é lembrado por case. Quem usa dois e abre
  sem login no antigo pode contar duas vezes.

## Não-objetivos

- Contar aberturas, tempo de leitura ou pino visto no mapa.
- Mostrar audiência a quem não é o autor.
- Notificar o autor.
