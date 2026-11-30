# Filosofia da marca — SoloForte

**Status:** ATIVO · **Canônico neste path**  
Agentes e pessoas leem este arquivo como identidade de produto. Em conflito com UI oportunista, esta filosofia vence.

Posicionamento: **SIMPLES. PODEROSO. SEU.**

Une o emocional da Apple, o pragmatismo da Microsoft e o rosto de quem usa o SoloForte no campo.

---

## Apple — “Menos é mais, e mais é mágico.”

**Por que a Apple domina?**

1. Experiência integrada e fluida — hardware + software = sinfonia.
2. Design minimalista, emocional e premium — tudo parece “limpo e poderoso”.
3. Narrativa forte de marca — não vendem produtos, vendem estilo de vida.
4. Controle absoluto da experiência — loja, suporte, atualizações, tudo no ecossistema.
5. Posicionamento aspiracional — quem usa, se sente parte de uma elite tecnológica.

## Microsoft — “Ferramenta do mundo real.”

**Por que a Microsoft está em todos os lugares?**

1. Familiaridade e ubiquidade — Word, Excel e PowerPoint estão em toda mesa de trabalho há décadas.
2. Foco em produtividade — eles vendem “fazer as coisas acontecerem”.
3. Compatibilidade e escalabilidade — serve do agro ao hospital, da escola à NASA.
4. Domínio corporativo — Active Directory, Azure, Teams, Office = ecossistema empresarial.
5. Confiabilidade — estabilidade, documentação e suporte global.

---

## Propósito

> Transformar complexidade em decisões simples e produtivas.

Fazer o difícil parecer fácil, com impacto real — do agro ao boardroom.

## Identidade visual / sensorial

- Design clean, fluído, com ícones expressivos (à la iOS + Lucida)
- Cores confiáveis e profissionais (azul, grafite, branco) + 1 cor vibrante para identidade
- Feedbacks sutis mas elegantes — animações rápidas, toques leves

Paleta e regras de execução: `.cursor/rules/soloforte-designer.mdc` e `design/sheets.md`.

## Comunicação (marketing + copy)

Linguagem:

- Frases curtas e certeiras
- Tom direto com toque emocional
- Frases aspiracionais, por exemplo:
  - Colheita começa com decisão.
  - Simples de usar. Impossível de largar.
  - Inteligência que trabalha por você.
  - Dados que se explicam sozinhos.

## Produto (app / sistema)

- Experiência fluída: o usuário nunca deve se perguntar “pra onde vou agora?”
- Foco em tarefas reais: tudo no sistema deve refletir a linguagem do campo, da gestão ou do dia a dia
- Sensação de domínio: como o Excel, a pessoa sente que pode moldar o sistema ao seu jeito

## Diferencial de mercado

Apple vende lifestyle. Microsoft vende produtividade.

O SoloForte vende **produtividade com identidade própria**: resultado prático (como Microsoft), experiência marcante (como Apple), com o rosto do cliente (personalização leve e identidade regional).

---

## Os três pilares como critério

Valem para consultor e produtor. Antes de entregar uma tela, responder:

| Pilar | Pergunta | Exemplo no app |
|---|---|---|
| **Simples** | A pessoa sabe o que fazer em seguida? | “Aguardando sua confirmação” no topo dos Plantios |
| **Poderoso** | O dado ajuda a decidir, sem afirmar o que o app não sabe? | Data passada sem resposta não vira “feita” (ADR-068) |
| **Seu** | A tela usa o contexto de quem está no campo? | Saudação com o nome; fazenda junto do talhão |

## Limites das frases aspiracionais

- Servem para divulgação e boas-vindas. Erro, aviso e confirmação seguem
  `docs/UX_TOM_DE_VOZ.md`: dizem o que houve e o próximo passo.
- Só prometer o que a função entrega hoje. “Inteligência que trabalha por
  você” exige uma função que decida ou sugira de fato.
- Afirmação absoluta (“Dados que se explicam sozinhos”, “Impossível de
  largar”) não entra na tela do app.

## Como o agente aplica

- Copy e empty states: frases curtas, diretas, sem jargão de engenharia na UI.
- Navegação Map-First: o próximo passo é óbvio; nunca deixar consultor nem produtor perdido.
- Visual: clean, premium, tokens existentes — não inventar paleta. Trocar a
  cor de identidade (verde hoje) ou a biblioteca de ícones é decisão separada,
  mesmo com a seção “Identidade visual” acima citando azul, grafite e branco.
- Feature nova: deve reduzir complexidade ou aumentar produtividade real no campo. Se não fizer nenhum dos dois, não entra.
- Story de marketing: um card por tipo de case. Sem ícone genérico, sem nota ou frase inventada. O que o cadastro não tem não aparece.
