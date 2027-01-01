import Foundation

struct AppResult: Codable, Equatable {
    let id: String
    let kind: String
    let title: String
    let subtitle: String
    let path: String
    let score: Double
    let actions: [String]
    let defaultAction: String
    let status: String?
    let copyValue: String?

    enum CodingKeys: String, CodingKey {
        case id, kind, title, subtitle, path, score, actions, defaultAction, status, copyValue
    }
}

struct QueryResultPayload: Codable, Equatable {
    let items: [AppResult]
}

struct ActionEffect: Codable, Equatable {
    let kind: String
    let value: String
}

struct ActionResultPayload: Codable, Equatable {
    let effect: ActionEffect
}

struct HelloResult: Codable, Equatable {
    let majorProtocol: Int
    let engineVersion: String
    let bloodVersion: String

    enum CodingKeys: String, CodingKey {
        case majorProtocol = "protocol"
        case engineVersion
        case bloodVersion
    }
}

struct EmptyResult: Codable, Equatable {}

struct JSONRPCErrorPayload: Codable, Equatable {
    let code: Int
    let message: String
}
