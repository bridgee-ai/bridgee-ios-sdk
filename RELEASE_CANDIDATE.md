# iOS 3.0.0 — candidato não publicado

Este incremento muda dryRun para não acessar a API e acrescenta identidade
persistente, consentimento no corpo e claim de entrega separado. As assinaturas
Swift/Obj-C continuam disponíveis. Ler [INSTALLATION_IDENTITY](docs/INSTALLATION_IDENTITY.md)
e [FIRST_OPEN_MIGRATION](docs/FIRST_OPEN_MIGRATION.md).

A versão 3.0.0 é uma preparação, não uma tag ou publicação. Não altera a release
SPM 2.0.0 nem publica CocoaPods. Registro, assinaturas, artefatos finais e aprovação
de release continuam necessários para distribuição. Não atualizar um lockfile de
cliente como se esta versão já estivesse no registry.

Os nativos Android/iOS candidatos 3.0.0 precisam ser publicados e verificados antes
de distribuir a ponte React Native com os novos pins. O protocolo correspondente
no backend/portal continua desativado e não implantado. Nenhum SDK, sozinho, ativa
contrato ou saldo de produção.

Ainda faltam app assinado/aparelho/loja, DDL e UL, restore/reinstall, Firebase/GA4,
identidade do app/replay e jornada real do cliente. A continuação iOS após a App
Store continua explícita, por exemplo reabrindo o link original. Não há transporte
automático de contexto pela App Store.
