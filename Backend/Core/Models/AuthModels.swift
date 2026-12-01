import Foundation

// MARK: - Server Info
public struct ServerInfo: Codable, Sendable {
    public let serverName: String?
    public let version: String?
    public let operatingSystem: String?
    public let id: String?
    public let localAddress: String?

    enum CodingKeys: String, CodingKey {
        case serverName = "ServerName"
        case version = "Version"
        case operatingSystem = "OperatingSystem"
        case id = "Id"
        case localAddress = "LocalAddress"
    }
}

// MARK: - Authentication
public struct AuthenticationRequest: Codable, Sendable {
    public let username: String
    public let pw: String

    enum CodingKeys: String, CodingKey {
        case username = "Username"
        case pw = "Pw"
    }
}

public struct AuthenticationResponse: Codable, Sendable {
    public let accessToken: String
    public let user: UserSessionDto
    public let serverId: String?

    enum CodingKeys: String, CodingKey {
        case accessToken = "AccessToken"
        case user = "User"
        case serverId = "ServerId"
    }
}

public struct UserSessionDto: Codable, Sendable {
    public let name: String
    public let id: String
    public let policy: UserPolicy?

    enum CodingKeys: String, CodingKey {
        case name = "Name"
        case id = "Id"
        case policy = "Policy"
    }
}

public struct UserPolicy: Codable, Sendable {
    public let isAdministrator: Bool

    enum CodingKeys: String, CodingKey {
        case isAdministrator = "IsAdministrator"
    }
}
