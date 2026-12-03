import Foundation

/// Estrutura para retornar os dados UTM obtidos da API
@objcMembers
public class UTMData:NSObject {
    @objc
    public let utm_source: String
    @objc
    public let utm_medium: String
    @objc
    public let utm_campaign: String
    /// resolved, unmatched, native_google_preserved ou dry_run; não é status financeiro.
    public let match_state: String
    
    public init(utm_source: String, utm_medium: String, utm_campaign: String) {
        self.utm_source = utm_source
        self.utm_medium = utm_medium
        self.utm_campaign = utm_campaign
        self.match_state = "resolved"
    }
    internal init(utm_source: String, utm_medium: String, utm_campaign: String, state: String) {
        self.utm_source = utm_source; self.utm_medium = utm_medium; self.utm_campaign = utm_campaign; self.match_state = state
    }
}

/// Entrada pública. Configuração é congelada por tentativa; não cruza tenants em voo.
@available(iOS 14.0, *)
@objc
public final class BridgeeSDK: NSObject {
    @objc public static let shared = BridgeeSDK()
    private struct Configuration {
        let provider: AnalyticsProvider
        let tenant: String
        let token: String
        let dryRun: Bool
    }
    private let configurationLock = NSLock()
    private var configuration: Configuration?
    private let identityStore: InstallationIdentityStore
    internal typealias Sender = (URLRequest, @escaping (Result<APIResponse, Error>) -> Void) -> Void
    private let sender: Sender
    public override init() { self.identityStore = InstallationIdentityStore(); self.sender = MatchTransport.send; super.init() }
    internal init(identityStore: InstallationIdentityStore, sender: @escaping Sender = MatchTransport.send) { self.identityStore = identityStore; self.sender = sender; super.init() }
    @objc public func configure(provider: AnalyticsProvider, tenantId: String, tenantKey: String, dryRun: Bool = false) {
        configurationLock.lock(); defer { configurationLock.unlock() }
        configuration = Configuration(provider: provider, tenant: tenantId,
            token: Data("\(tenantId);\(tenantKey)".utf8).base64EncodedString(), dryRun: dryRun)
    }
    private func snapshot() -> Configuration? {
        configurationLock.lock(); defer { configurationLock.unlock() }; return configuration
    }
    @objc public func firstOpen(with matchBundle: MatchBundle, completion: @escaping ((UTMData?, String?) -> Void)) {
        firstOpenInternal(with: matchBundle, consent: nil, completion: completion)
    }
    @objc public func firstOpen(with bundle: MatchBundle, consentGranted: Bool,
                               preserveNativeGoogleAttribution: Bool,
                               completion: @escaping ((UTMData?, String?) -> Void)) {
        guard consentGranted else { completion(nil, "attribution_consent_required"); return }
        if preserveNativeGoogleAttribution { completion(emptyUTMs(state: "native_google_preserved"), nil); return }
        firstOpenInternal(with: bundle, consent: true, completion: completion)
    }
    private func firstOpenInternal(with bundle: MatchBundle, consent: Bool?, completion: @escaping ((UTMData?, String?) -> Void)) {
        guard let configuration = snapshot() else { completion(nil, APIError.unconfigured.localizedDescription); return }
        guard !configuration.dryRun else { completion(emptyUTMs(state: "dry_run"), nil); return }
        let metadata = bundle.snapshotMetadata(), store = identityStore
        DispatchQueue.global(qos: .utility).async {
            let request: URLRequest
            do {
                request = try Self.buildRequest(metadata: metadata, tenant: configuration.tenant,
                    token: configuration.token, consent: consent, store: store)
            } catch { completion(nil, "installation_store_unavailable"); return }
            self.sender(request) { result in
                switch result {
                case .success(let response):
                    do { try self.deliver(response, tenant: configuration.tenant, provider: configuration.provider) }
                    catch { completion(nil, "installation_store_unavailable"); return }
                    completion(UTMData(utm_source: response.utm_source, utm_medium: response.utm_medium, utm_campaign: response.utm_campaign), nil)
                case .failure(let error):
                    if let api = error as? APIError, case .notFound = api { completion(self.emptyUTMs(), nil) }
                    else { completion(nil, (error as? APIError)?.localizedDescription ?? "attribution_request_failed") }
                }
            }
        }
    }
    internal static func buildRequest(metadata: [APIRequest.MetadataEntry], tenant: String, token: String,
                                     consent: Bool?, store: InstallationIdentityStore) throws -> URLRequest {
        if consent == false { throw InstallationIdentityStore.Failure.unavailable }
        let identity = try store.getOrCreate(tenant: tenant)
        var request = URLRequest(url: URL(string: "https://api.bridgee.ai/match")!)
        request.httpMethod = "POST"; request.timeoutInterval = 12
        request.setValue(token, forHTTPHeaderField: "x-tenant-token")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("BridgeeSDK/3.0.1", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONEncoder().encode(APIRequest(metadata: metadata, installationID: identity, consentGranted: consent))
        return request
    }
    internal func deliverAttribution(_ response: APIResponse, tenantId: String) throws {
        guard let configuration = snapshot(), !configuration.dryRun else { return }
        try deliver(response, tenant: tenantId, provider: configuration.provider)
    }
    private func deliver(_ response: APIResponse, tenant: String, provider: AnalyticsProvider) throws {
        guard try identityStore.claimDelivery(tenant: tenant) else { return }
        let params: [String: Any] = ["utm_source": response.utm_source, "utm_medium": response.utm_medium,
            "utm_campaign": response.utm_campaign, "source": response.utm_source,
            "medium": response.utm_medium, "campaign": response.utm_campaign]
        let prefix = tenant.replacingOccurrences(of: "-", with: "_")
        provider.logEvent(name: "\(prefix)_campaign_details", parameters: params)
        provider.logEvent(name: "campaign_details", parameters: params)
        provider.setUserProperty(name: "install_source", value: response.utm_source)
        provider.setUserProperty(name: "install_medium", value: response.utm_medium)
        provider.setUserProperty(name: "install_campaign", value: response.utm_campaign)
    }
    private func emptyUTMs(state: String = "unmatched") -> UTMData { UTMData(utm_source: "", utm_medium: "", utm_campaign: "", state: state) }
}
