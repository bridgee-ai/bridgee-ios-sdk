# Bridgee iOS SDK 3.0.1

A versão 3.0.0 implementa identidade persistente,
consentimento explícito e retentativas de match sem repetir a tentativa de entrega
da campanha. Ler a [migração](docs/INSTALLATION_IDENTITY.md) e os
[distribuição e limites](RELEASE_CANDIDATE.md). iOS 14+, Swift 5.5+, sem dependências de
Firebase ou bibliotecas externas; usa Foundation, CryptoKit e SQLite do sistema.

A correção 3.0.1 usa `NSPrivacyCollectedDataTypeProductInteraction` no manifesto
de privacidade, conforme o enum Apple. A versão 3.0.0 continha o identificador
inválido `NSPrivacyCollectedDataTypeUsageData`; atualizar o pin antes de validar
ou distribuir um app. O contrato de atribuição da versão 3 permanece o mesmo.

## Instalar

No Swift Package Manager, produto/module `BridgeeSDK`. Usar a tag
`3.0.1` e conferir seu commit nas
[Releases](https://github.com/bridgee-ai/bridgee-ios-sdk/releases):

```swift
.package(url: "https://github.com/bridgee-ai/bridgee-ios-sdk.git", from: "3.0.1")
```

No CocoaPods, o nome é `BridgeeAiSDK` e o module importado é `BridgeeAiSDK`.
Tag SPM não publica pod. O podspec corresponde a 3.0.1, mas a publicação no CocoaPods é independente:
verificar o registry antes de mudar Podfile/lockfile de cliente. A tag SPM não
substitui versões anteriores nem altera aplicativos já distribuídos.

## Implementar

O host fornece um `AnalyticsProvider` com `logEvent(name:parameters:)` e
`setUserProperty(name:value:)`. Pode encaminhar essas chamadas ao Firebase.
Bridgee entrega somente `campaign_details`, sua variante do tenant e propriedades
`install_*`. Firebase é dono de `first_open` e `purchase`.

Chamar a variante explícita depois da decisão do CMP/consentimento. Preservar
atribuição Google válida. O host deve manter um marcador durável de elegibilidade
à primeira instalação e distinguir apps existentes/atualizações; instalar uma
versão nova do SDK não transforma um usuário antigo em nova instalação faturável.
Não marcar tentativa como concluída antes da resposta: ela pode precisar de retry.

```swift
import BridgeeSDK

func attributeEligibleInstall(
    provider: AnalyticsProvider,
    tenantId: String,
    tenantKey: String,
    consentGranted: Bool,
    preserveNativeGoogle: Bool,
    completion: @escaping (UTMData?, String?) -> Void
) {
    let sdk = BridgeeSDK()
    sdk.configure(provider: provider, tenantId: tenantId, tenantKey: tenantKey)
    sdk.firstOpen(
        with: MatchBundle(),
        consentGranted: consentGranted,
        preserveNativeGoogleAttribution: preserveNativeGoogle,
        completion: completion
    )
}
```

`tenantKey` é credencial móvel extraível, não segredo do backend. Nunca colocar
credencial de produtor, Stripe ou GitHub no app. MatchBundle aceita parâmetros
opcionais, mas não é necessário enviar nome, e-mail ou telefone para esse fluxo.
O callback tem **dois** argumentos, dados e erro. O SDK não requer async/await.

`UTMData.match_state` distingue:

| Estado | Comportamento |
| --- | --- |
| `resolved` | HTTP 200 com UTMs; pode ser orgânico. Não comprova pagamento. |
| `unmatched` | HTTP 404, UTMs vazias sem erro. Permite retry limitado com o mesmo ID. |
| `native_google_preserved` | Nenhuma consulta; manter origem nativa. |
| `dry_run` | Nenhuma rede, persistência ou analytics. |

Não interpretar UTMs vazias como prova de conclusão do match. Para erros,
recuperar conectividade/saldo/conexão conforme o serviço e retentar sem limpar o
registro. O SDK não agenda retries automaticamente. A assinatura antiga de
firstOpen continua disponível, mas não inventa consentimento e não atende ao
caminho medido que o exige.

## Estado, teste e privacidade

SQLite grava UUID por tenant antes da rede. Um claim separado limita a tentativa
de entregar campanha. Crash ou falha após esse claim pode perder a entrega;
não há garantia de exatamente uma entrega. Reconfigurar não troca o tenant ou
provider de uma requisição já iniciada.

`dryRun=true` mudou em 3.0.0: retorna UTMs vazias antes de rede/persistência. Para
testar atribuição, usar tenant de teste separado e dryRun falso com consentimento.
O protocolo de medição correspondente no backend/portal ainda é candidato.

O diretório usa proteção local e orientação de exclusão de backup. Restore,
reinstalação e transferência entre aparelhos precisam de teste; a orientação Apple
não garante exclusão de todo backup. O UUID não atesta uma instalação legítima.
O Privacy Manifest é fornecido por SPM e CocoaPods; não certifica conformidade do
app, que deve revisar a própria coleta e integração.

## DDL e Universal Links

O [resolver de destino](Sources/BridgeeSDK/DeferredLinkResolver.swift) resolve
contexto de navegação com allowlists. O host precisa configurar AASA/Associated
Domains, tratar rotas permitidas e autenticação, e reconhecer o destino depois de
mostrá-lo. No iOS, a retomada após App Store exige continuação explícita, por
exemplo reabrir o link original. Não há transporte automático de contexto pela
loja nem prova de instalação a partir de um deep link.

## Validar a fonte

```sh
swift test
xcodebuild -scheme BridgeeSDK -sdk iphonesimulator -configuration Debug \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
pod lib lint BridgeeAiSDK.podspec --platforms=ios --allow-warnings
```

Testes locais não substituem build do cliente, app assinado, aparelho, loja,
DDL/UL, identidade/replay, integração real com medição, Stripe e Firebase/GA4.
