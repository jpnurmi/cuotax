// SPDX-License-Identifier: MIT

import Foundation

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

  func availableUpdate() async -> String? {
    guard let buildCommit, Self.isCommit(buildCommit),
      let releaseRequest = Self.request(path: "/releases/latest")
    else { return nil }

    do {
      let release = try await load(releaseRequest)
      guard let tag = Self.latestReleaseTag(in: release),
        let compareRequest = Self.request(
          path: "/compare/\(buildCommit)...\(Self.pathSegment(tag))")
      else { return nil }
      let comparison = try await load(compareRequest)
      return try Self.hasUpdate(in: comparison) ? tag : nil
    } catch {
      return nil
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
    guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode)
    else { throw URLError(.badServerResponse) }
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
