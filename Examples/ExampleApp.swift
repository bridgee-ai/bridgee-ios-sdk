import Foundation
import BridgeeSDK

/// Adaptar ao CMP e ao marcador durável de primeira instalação do host.
/// Este exemplo não produz um first_open Firebase nem prova de instalação.
func resolveEligibleInstallation(
    provider: AnalyticsProvider,
    tenantId: String,
    tenantKey: String,
    eligibleFirstInstallation: Bool,
    consentGranted: Bool,
    preserveNativeGoogleAttribution: Bool,
    completion: @escaping (UTMData?, String?) -> Void
) {
    guard eligibleFirstInstallation else { completion(nil, "installation_not_eligible"); return }
    let sdk = BridgeeSDK()
    sdk.configure(provider: provider, tenantId: tenantId, tenantKey: tenantKey)
    sdk.firstOpen(with: MatchBundle(), consentGranted: consentGranted,
                  preserveNativeGoogleAttribution: preserveNativeGoogleAttribution) { data, error in
        // O host pode agendar retry limitado se error != nil ou match_state == unmatched.
        // Não limpar a identidade nem marcar instalação concluída antes da resposta.
        completion(data, error)
    }
}
