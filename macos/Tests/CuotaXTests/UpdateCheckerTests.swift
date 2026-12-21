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

  #expect(await checker.availableUpdate() == "v0.1.0")
}

@Test func ignoresCurrentOrInvalidBuild() async {
  let buildCommit = String(repeating: "a", count: 40)
  let current = UpdateChecker(buildCommit: buildCommit) { request in
    let url = request.url?.absoluteString ?? ""
    if url.hasSuffix("/releases/latest") {
      return Data(#"{"tag_name":"v0.1.0"}"#.utf8)
    }
    return Data(#"{"status":"behind","ahead_by":0}"#.utf8)
  }
  #expect(await current.availableUpdate() == nil)

  let invalid = UpdateChecker(buildCommit: "development") { _ in
    Issue.record("Invalid commits should not make a request")
    return Data()
  }
  #expect(await invalid.availableUpdate() == nil)
}

@Test func ignoresMissingRelease() async {
  let checker = UpdateChecker(buildCommit: String(repeating: "a", count: 40)) { _ in
    Data("{}".utf8)
  }
  #expect(await checker.availableUpdate() == nil)
}
