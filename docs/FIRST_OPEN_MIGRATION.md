# firstOpen: API preservada, entrega analytics alterada

Versões do protocolo: Android 3.0.0, iOS 3.0.0 e React Native 0.2.0. A distribuição de cada plataforma é independente; conferir os registries e tags oficiais. Esta nota não confirma atualização de aplicativos clientes.

- `firstOpen`, MatchBundle, retorno UTM e callback/completion/Promise existentes continuam disponíveis. Não substituir chamadas do app por um evento manual Firebase.
- Bridgee deixa deliberadamente de entregar `first_open` e `<tenant>_first_open` ao AnalyticsProvider. Firebase é o responsável por `first_open`; a integração de ecommerce existente continua responsável por `purchase`, sem duplicação pela Bridgee.
- Permanecem `campaign_details`, `<tenant>_campaign_details` e as propriedades `install_source`, `install_medium` e `install_campaign`. Hífens do tenant são normalizados para sublinhados nos nomes dos eventos. Os parâmetros de campanha conservam `utm_source`, `utm_medium`, `utm_campaign`, `source`, `medium` e `campaign`.
- RN novo filtra os dois nomes first_open mesmo quando ligado aos SDKs nativos antigos. Isso não atualiza os binários nativos e não promete outras funcionalidades novas dos nativos. Eventos não-alvo continuam passando pelo provider.
- No candidato iOS 3.0.0, `dryRun=true` retorna UTMs vazias, sem API, persistência ou analytics. Esta mudança substitui o comportamento de 2.0.0. Ver INSTALLATION_IDENTITY.md.

## Antes do rollout

Inventariar relatórios, funis, audiências, conversões e exports que dependam de `<tenant>_first_open` ou de parâmetros Bridgee no `first_open`. Esses eventos customizados deixam de chegar nas versões novas; não interpretar a queda como perda de instalações. Usar o `first_open` nativo Firebase para a métrica de primeira abertura, registrando a mudança de definição/data/versão. O `<tenant>_first_open` antigo era emitido após match, não comprovava instalação. A primeira abertura nativa pode representar outra população e outra contagem; tratar a transição como quebra de série/critério, sem equivalência histórica automática ou backfill fabricado. Não somar `campaign_details` e sua variante do tenant: são duas entregas da mesma campanha.

Um retorno de match ou uma entrega de campanha não é um registro idempotente de instalação. Chamadas repetidas podem consultar novamente com o mesmo UUID. A entrega de campanha tem claim persistente separado; crash ou falha após o claim pode perder a entrega. Não há garantia de exactly-once. As propriedades `install_*` não são identidade de instalação. Não usar essa contagem para faturamento. O candidato de medição depende de contrato e recibo no backend/portal, ainda não implantados; UUID e campanha não comprovam instalação legítima.

## Validação de compatibilidade

No repositório React Native, o teste `tests/first-open-contract.cjs` verifica com ponte local simulada: configuração, MatchBundle com caracteres especiais, retorno e erro sem substituição, resultado vazio, parâmetros/propriedades do provider, exceções do provider, dryRun encaminhado, chamadas repetidas, reconfiguração e filtro seletivo com tenant contendo hífen. Ele executa a fonte candidata e, opcionalmente, o CommonJS efetivamente distribuído no npm antigo:

```sh
node --test tests/first-open-contract.cjs
BRIDGEE_LEGACY_SDK=/caminho/pacote-0.1.0-extraido/package node --test tests/first-open-contract.cjs
```

No segundo comando a expectativa registra os quatro eventos legados; no primeiro, apenas os dois eventos de campanha. A ponte simulada não comprova HTTP, comportamento nativo, instalação pela loja ou Firebase/GA4. A comparação de fonte iOS 1.1.1 e bytecode Android 2.3.0 confirma os quatro eventos legados; os testes nativos de entrega candidatos verificam a retirada dos dois first_open. Assinaturas preservadas não significam comportamento analytics idêntico.

Para homologar um app, registrar versões/lockfiles, testar callback/payload antes e depois, e validar Firebase/GA4 separadamente em build de homologação. Sem versão, lockfile, build e logs do cliente, não é possível concluir que ocorreu regressão nele. Publicar o SDK não altera um app já instalado.

## Versionamento e dependências

A mudança na entrega analytics é incompatível para consumidores desses eventos. Android usa major 3.0.0; a política analytics mudou no iOS 2.0.0, e a identidade/dryRun mudam novamente no iOS 3.0.0. Em particular, o intervalo CocoaPods `~> 1.1` aceita 1.2.0, mas não 2.0.0: manter a nova política fora de 1.x evita uma atualização indireta pelo RN antigo. React Native passa de 0.1.0 para 0.2.0.

A distribuição RN 0.2.0 depende de verificar os artefatos Android/iOS 3.0.0 nos registries. Os pins de uma preparação local não provam publicação, instalação ou build do cliente. O procedimento está documentado em `docs/NATIVE_PINS_AFTER_PUBLICATION.md` do repositório React Native.
