# ADR 013: Submódulo de Relatórios (consultoria/relatorios)

**Status:** Aceito
**Data:** 28 de Fevereiro de 2026

## Contexto

Foi necessário criar o submódulo `relatorios/` dentro de `consultoria/` para a gestão do cadastro de relatórios com integração offline-first. As exigências incluem a criação de uma entidade alinhada ao padrão SQLite do aplicativo, implementada rigorosamente com a Clean Architecture.

## Decisão

Foi criado o submódulo interno `relatorios/` dentro do módulo `consultoria/`.
A estrutura utilizada foi a seguinte:
- **Domain:** Entidade `Relatorio` com UUID v4 e Enum de SyncStatus, além do contrato `IReportRepository`.
- **Infra:** Implementação de `ReportRepositoryImpl` fazendo uso base de Sqflite e do `DatabaseHelper` universal.
- **Application:** Providers autoDispose via Riverpod_Annotation cobrindo busca de listas completas e filtros com pesquisa interativa.
- **Presentation:** Criação da página `RelatoriosScreen` (acessível pelo namespace `/consultoria/`). O SmartButton da página utiliza o comportamento Map-First, regressando a `context.go('/map')`.

## Consequências

- Nenhuma fronteira externa de módulo foi cruzada.
- O Score 90 continua mantido de acordo com as validações de arquitetura pré-estabelecidas e garantias de isolamento.
- Arquivos de roteamento como `app_router.dart` foram refatorados sob a garantia de um substituto limpo e funcional.

---

## Estado atual (Dez/2026)

O submódulo `lib/modules/consultoria/relatorios/` existe e a rota é `/consultoria/relatorios` (`lib/core/router/app_routes.dart:31`, `app_router.dart:164-166`). Os nomes da decisão original não batem com o código:

- Não há `lib/modules/consultoria/relatorios/domain/entities/relatorio.dart` nem classe `Relatorio` / `IReportRepository` / `ReportRepositoryImpl` em `lib/`.
- A entidade vigente é `RelatorioTecnico` (`lib/modules/consultoria/relatorios/models/relatorio_tecnico.dart:18`). O contrato é `IRelatorioRepository` (`repositories/i_relatorio_repository.dart:14`), implementado em `relatorio_repository_impl.dart`.
- Persistência local: tabela `relatorios` (`data/relatorio_table.dart:13`), criada em V32 com `client_id TEXT NOT NULL` (`lib/core/database/database_migrations_v24_v38.dart:321-326`). Remoto: `relatorios_v2` (`data/relatorio_sync_service.dart:39`).
- A tela é `RelatoriosScreen` em `presentation/relatorios_page.dart:233`. Schema SQLite vigente: v65 (`lib/core/database/database_helper.dart:29`).
