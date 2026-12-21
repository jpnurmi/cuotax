// SPDX-License-Identifier: MIT

import Foundation

enum UpdateCheckResult: Equatable, Sendable {
  case update(String)
  case current
  case unknown
}

enum UpdateCheckError: Error {
  case notFound
}

struct UpdateChecker: Sendable {
  typealias Loader = @Sendable (URLRequest) async throws -> Data

  private static let apiURL = "https://api.github.com/repos/jpnurmi/cuotax"
  private let buildCommit: String?
  private let load: Loader

  init(
    buildCommit: String? = Bundle.main.object(forInfoDictionaryKey: "CuotaXBuildCommit") as? String,
    load: @escaping Loader = UpdateChecker.load
  ) {
    self.buildCommit = buildCommit
    self.load = load
  }

  func check() async -> UpdateCheckResult {
    guard let buildCommit, Self.isCommit(buildCommit),
      let releaseRequest = Self.request(path: "/releases/latest")
    else { return .unknown }

    let release: Data
    do {
      release = try await load(releaseRequest)
    } catch UpdateCheckError.notFound {
      return .current
    } catch {
      return .unknown
    }

    guard let tag = Self.latestReleaseTag(in: release),
      let compareRequest = Self.request(
        path: "/compare/\(buildCommit)...\(Self.pathSegment(tag))")
    else { return .unknown }

    do {
      let comparison = try await load(compareRequest)
      let hasUpdate = try Self.hasUpdate(in: comparison)
      return hasUpdate ? .update(tag) : .current
    } catch {
      return .unknown
    }
  }

  static func latestReleaseTag(in data: Data) -> String? {
    guard let release = try? JSONDecoder().decode(Release.self, from: data),
      !release.tagName.isEmpty
    else { return nil }
    return release.tagName
  }

  static func hasUpdate(in data: Data) throws -> Bool {
    let comparison = try JSONDecoder().decode(Comparison.self, from: data)
    return comparison.status == "ahead" && comparison.aheadBy > 0
  }

  private static func request(path: String) -> URLRequest? {
    guard let url = URL(string: "\(apiURL)\(path)") else { return nil }
    var request = URLRequest(url: url)
    request.timeoutInterval = 15
    request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
    request.setValue("CuotaX", forHTTPHeaderField: "User-Agent")
    return request
  }

  private static func pathSegment(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
  }

  private static func isCommit(_ value: String) -> Bool {
    value.count == 40 && value.allSatisfy { $0.isHexDigit && !$0.isUppercase }
  }

  private static func load(_ request: URLRequest) async throws -> Data {
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let response = response as? HTTPURLResponse
    else { throw URLError(.badServerResponse) }
    if response.statusCode == 404 { throw UpdateCheckError.notFound }
    guard (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
    return data
  }
}

private struct Release: Decodable {
  let tagName: String

  enum CodingKeys: String, CodingKey {
    case tagName = "tag_name"
  }
}

private struct Comparison: Decodable {
  let status: String
  let aheadBy: Int

  enum CodingKeys: String, CodingKey {
    case status
    case aheadBy = "ahead_by"
  }
}
