import Foundation

/// Um contêiner para dados de identificação do usuário
/// a serem enviados para o backend de match.
@objc
public class MatchBundle: NSObject {
    // Usa um dicionário interno para armazenar os pares de chave-valor.
    private var metadata: [String: String] = [:]
    private let lock = NSLock()

    /// Adiciona um par de chave-valor personalizado.
    public func setCustom(key: String, value: String) {
        lock.lock(); defer { lock.unlock() }; metadata[key] = value
    }

    /// Define o nome do usuário.
    public func set(name: String) {
        setCustom(key: "user_name", value: name)
    }

    /// Define o e-mail do usuário.
    public func set(email: String) {
        setCustom(key: "user_email", value: email)
    }

    /// Define o telefone do usuário.
    public func set(phone: String) {
        setCustom(key: "user_phone", value: phone)
    }

    /// Define o Google Click ID (gclid).
    public func set(gclid: String) {
        setCustom(key: "gclid", value: gclid)
    }
    
    // Função interna para formatar os dados para a API
    // Conforme o contrato: {"metadata": [{"key": "...", "value": "..."}]}
    internal func asAPIBody() -> Data? {
        let apiMetadata = snapshotMetadata()
        let requestBody = APIRequest(metadata: apiMetadata)
        return try? JSONEncoder().encode(requestBody)
    }
    internal func snapshotMetadata() -> [APIRequest.MetadataEntry] {
        lock.lock(); defer { lock.unlock() }
        return metadata.keys.sorted().map { APIRequest.MetadataEntry(key: $0, value: metadata[$0]!) }
    }

}