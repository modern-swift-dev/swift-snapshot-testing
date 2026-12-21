#if canImport(Testing)
    import Foundation
    import SnapshotTesting
    import Testing

    extension BaseSuite {
        @MainActor struct FailureMessageTests {
            @Test func thrownErrorIsDescribed() async {
                let expected = #"Threw error: ServerError(reason: "status 500")"#

                #expect(verifySnapshot(of: try fail(ServerError(reason: "status 500")), as: .lines) == expected)
                #expect(
                    await verifySnapshotAsync(of: try fail(ServerError(reason: "status 500")), as: .lines) == expected
                )
            }

            @Test func thrownLocalizedErrorUsesItsDescription() {
                #expect(verifySnapshot(of: try fail(OfflineError()), as: .lines) == "The server is offline.")
            }

            private func fail(_ error: any Error) throws -> String {
                throw error
            }
        }
    }

    private struct ServerError: Error {
        let reason: String
    }

    private struct OfflineError: LocalizedError {
        var errorDescription: String? {
            "The server is offline."
        }
    }
#endif
