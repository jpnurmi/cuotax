// SPDX-License-Identifier: MIT

import Foundation
import Testing

@testable import CuotaX

@Test func detectsAvailableUpdate() async {
  let buildCommit = String(repeating: "a", count: 40)
  let checker = UpdateChecker(buildCommit: buildCommit) { request in
    let url = request.url?.absoluteString ?? ""
    if url.hasSuffix("/releases/latest") {
      return Data(#"{"tag_name":"v0.1.0"}"#.utf8)
    }
    #expect(url.hasSuffix("/compare/\(buildCommit)...v0.1.0"))
    return Data(#"{"status":"ahead","ahead_by":2}"#.utf8)
  }

  #expect(await checker.check() == .update("v0.1.0"))
}

@Test func detectsCurrentOrInvalidBuild() async {
  let buildCommit = String(repeating: "a", count: 40)
  let current = UpdateChecker(buildCommit: buildCommit) { request in
    let url = request.url?.absoluteString ?? ""
    if url.hasSuffix("/releases/latest") {
      return Data(#"{"tag_name":"v0.1.0"}"#.utf8)
    }
    return Data(#"{"status":"behind","ahead_by":0}"#.utf8)
  }
  #expect(await current.check() == .current)

  let invalid = UpdateChecker(buildCommit: "development") { _ in
    Issue.record("Invalid commits should not make a request")
    return Data()
  }
  #expect(await invalid.check() == .unknown)
}

@Test func clearsMissingRelease() async {
  let checker = UpdateChecker(buildCommit: String(repeating: "a", count: 40)) { _ in
    throw UpdateCheckError.notFound
  }
  #expect(await checker.check() == .current)
}

@Test func ignoresInconclusiveChecks() async {
  let buildCommit = String(repeating: "a", count: 40)
  let malformed = UpdateChecker(buildCommit: buildCommit) { _ in
    Data("{}".utf8)
  }
  #expect(await malformed.check() == .unknown)

  let invalidComparison = UpdateChecker(buildCommit: buildCommit) { request in
    let url = request.url?.absoluteString ?? ""
    if url.hasSuffix("/releases/latest") {
      return Data(#"{"tag_name":"v0.1.0"}"#.utf8)
    }
    return Data("not json".utf8)
  }
  #expect(await invalidComparison.check() == .unknown)
}
