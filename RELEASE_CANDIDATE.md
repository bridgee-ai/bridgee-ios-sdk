# iOS 3.0.1 — distribuição e limites

A correção 3.0.1 substitui uma categoria inválida do manifesto pelo valor Apple
ProductInteraction. Um contrato novo testa o manifesto efetivamente empacotado,
incluindo categorias, propósitos e flags booleanas.

A fonte 3.0.0 muda dryRun para não acessar a API e acrescenta identidade
persistente, consentimento no corpo e claim de entrega separado. As assinaturas
Swift/Obj-C continuam disponíveis. Ler [INSTALLATION_IDENTITY](docs/INSTALLATION_IDENTITY.md)
e [FIRST_OPEN_MIGRATION](docs/FIRST_OPEN_MIGRATION.md).

Swift Package Manager resolve a tag Git `3.0.1` no repositório oficial e o produto
`BridgeeSDK`. Fixar a tag/commit no Package.resolved e validar o app consumidor.
A disponibilidade deve ser conferida nas Releases; preparar ou integrar uma PR
não cria uma tag automaticamente. As tags anteriores permanecem imutáveis.

CocoaPods é uma distribuição separada: o podspec usa nome `BridgeeAiSDK`, versão
3.0.1 e source tag `3.0.1`. Uma release SPM não publica esse pod. Não atualizar
Podfile/lockfile para uma versão ausente no registry. A ponte React Native só
pode atualizar os pins após verificar também o Android 3.0.0 no Maven.

O protocolo de débito correspondente no backend/portal continua desativado e não
implantado. Nenhum SDK, sozinho, ativa contrato ou saldo de produção. A tag SPM
não é prova de débito, aparelho legítimo ou conclusão de instalação de cliente.

A validação da fonte inclui SQLite real, transporte limitado, consentimento,
retentativas, isolamento por tenant, typecheck do helper, build iOS Simulator e
lint do podspec. Continuam necessários app assinado/aparelho/loja, DDL e UL,
restore/reinstall, Firebase/GA4, identidade/replay e jornada real do cliente.
A continuação iOS após App Store é explícita, por exemplo reabrindo o link
original. Não há transporte automático de contexto pela App Store.
