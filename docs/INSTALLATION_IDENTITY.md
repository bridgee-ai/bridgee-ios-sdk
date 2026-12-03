# Identidade e retentativas — candidato iOS 3.0.0

Esta fonte prepara uma versão nova, sem alterar a tag SPM 2.0.0 ou publicar um
pod. O comportamento de dryRun muda; por isso a preparação usa versão major nova.
O backend/portal correspondente permanece candidato, desativado e não implantado.

## Estado por instalação

O SDK grava um UUID v4 minúsculo por tenant em SQLite privado em Application
Support. Lock de processo/arquivo e transação exclusiva serializam a criação;
synchronous FULL faz o commit antes de enviar a consulta. Contenção no lock de
arquivo falha sem esperar indefinidamente por outro processo suspenso; o host
pode retentar com o mesmo estado depois. Rotação de chave e
recriação do SDK não trocam o ID. A chave móvel fica no header; não há credencial
de produtor de consumo no SDK ou no banco.

Arquivo corrompido, truncado ou sem permissão falha fechado, sem apagar o banco,
gerar outra identidade ou iniciar rede. O banco usa proteção até o primeiro
desbloqueio no iOS e permissão 0600; a pasta é 0700. O tamanho do arquivo é usado
somente para impedir regeneração após truncamento, declarado no Privacy Manifest
com FileTimestamp/C617.1. Esse metadata não sai do aparelho.

O SDK marca a pasta com `isExcludedFromBackup`. Conforme a
[documentação Apple](https://developer.apple.com/documentation/foundation/optimizing-your-app-s-data-for-icloud-backup),
isso é uma orientação ao sistema, não garantia de exclusão de todo backup ou
restore. Restauro, reinstalação e transferência entre aparelhos precisam de teste
no app real. Não usar Keychain compartilhado nem um ID de publicidade como
substituto para esta identidade de instalação.

O UUID identifica o estado criado pelo SDK, não prova quando o app foi instalado
nem atesta aparelho/usuário. Ao migrar apps existentes, o host precisa distinguir
usuários já instalados: não tratar atualização do SDK ou clique de reengajamento
como instalação nova faturável. A migração do marcador de primeira abertura e
os controles de identidade/replay ainda precisam de validação antes de cobrança.

## Chamadas e entrega de campanha

Usar a assinatura com `consentGranted:true` e
`preserveNativeGoogleAttribution:false`. Ela envia `consent_granted:true` e
`installation_id` fora de metadata. Um campo homônimo no MatchBundle não substitui
a identidade nativa. A assinatura antiga permanece disponível, mas não inventa
consentimento e não atende ao caminho medido que exige consentimento explícito.

Negação de consentimento e Google nativo preservado não acessam rede nem estado.
No candidato 3.0.0, dryRun retorna UTMs vazias antes de qualquer persistência,
referrer/rede ou analytics. Em 2.0.0 dryRun ainda consultava a API. Para testar
atribuição, usar tenant de teste separado, dryRun falso e consentimento explícito.

`UTMData.match_state` distingue resolved, unmatched, native_google_preserved e
dry_run, sem prometer status financeiro. Uma resposta 404 retorna unmatched e
UTMs vazias sem erro. Ela não reivindica a
entrega da campanha: uma nova tentativa com o mesmo UUID pode receber a captura
depois do processamento da fila. Este incremento não agenda retries sozinho.
O host precisa chamá-lo novamente quando apropriado, sem criar outro ID.

A tentativa de entregar campanha tem claim SQLite separado, comprometido antes
do provider. Repetir match não repete os dois eventos da campanha. Crash ou falha
depois do commit pode perder toda ou parte da entrega; é no máximo uma tentativa,
sem promessa de exatamente uma entrega. Firebase continua dono de first_open e
purchase. Configuração, tenant e provider são congelados por tentativa; uma
reconfiguração não desvia uma resposta em voo para outro provider.

O wrapper de implementação anterior, que marca a primeira abertura antes da
consulta, precisa ser migrado para permitir match recuperável. O React Native
também precisa encaminhar a política ao método nativo novo, em vez de apenas
validá-la em JavaScript e chamar o método legado.

## Transporte e validação

URLSession é efêmero, sem cookies, cache ou credenciais persistentes. O destino
é fixo HTTPS. Redirects não encaminham o token. O corpo é limitado a 16 KiB antes
de acumular/decodificar; erros HTTP não acumulam seu corpo. Somente 200 é sucesso. Erros HTTP retornam o código estável
match_http_error:STATUS (por exemplo 402 para saldo, 409 para conflito e 503
para indisponibilidade), sem corpo do servidor.
Request idle timeout é 12 segundos e resource timeout é 20 segundos. Textos de
erro externos não são devolvidos ou logados como mensagens de rede.

Testes locais usam SQLite real para reabertura, concorrência e corrupção. O fluxo
do SDK usa transporte injetado, e os limites do transporte usam callbacks reais
do delegate com tasks não iniciadas. Esses testes não fazem chamadas a produção
nem comprovam comportamento em aparelho ou tráfego real. Build de Simulator e
lint CocoaPods validam compilação/integração, sem assinatura ou publicação.

Continuam pendentes SDKs publicados, ponte RN, provisionamento live, protocolo
real entre serviços, identidade do app, Stripe, DDL/UL via loja e GA4 em aparelho.
No iOS, a retomada depois da App Store continua explícita; não há transporte
automático do contexto de instalação pela loja.
