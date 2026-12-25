import ArgumentParser
import Foundation
import TicklerCore

struct UpdateCheckJSON: Encodable {
    let channel: InstallChannel
    let current: ReleaseVersion
    let latest: ReleaseVersion
    let releaseURL: String
    let updateAvailable: Bool
}

struct UpgradeCommand: TicklerSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "upgrade",
        abstract: "Checks for a newer release and, for a Homebrew install, upgrades the cask and the skill."
    )

    @OptionGroup var options: GlobalOptions
    @Flag(help: "Only check: exit 10 when a newer version is available, 0 when up to date.") var check = false
    @Flag(help: "Print JSON: the check, or the upgrade result.") var json = false
    @Flag(help: "Reopen Tickler.app when done (used by the app).") var relaunch = false

    func execute(_ context: CLIContext) throws {
        // Reopened from here on every path but those where the Upgrader did it, or another upgrade owns it.
        var needsRelaunch = relaunch && !check
        do {
            try perform(context, needsRelaunch: &needsRelaunch)
        } catch {
            reopenApp(context, if: needsRelaunch)
            throw error
        }
        reopenApp(context, if: needsRelaunch)
    }

    private func reopenApp(_ context: CLIContext, if needed: Bool) {
        guard needed else { return }
        let arguments = Upgrader.openArguments(applicationExists: context.fileExists)
        _ = waitFor { await Result { try await context.upgradeRunner.run("/usr/bin/open", arguments) } }
    }

    private func perform(_ context: CLIContext, needsRelaunch: inout Bool) throws {
        var environment = context.environment
        if let db = options.db {
            environment["TICKLER_DB"] = db
        }
        let channel = InstallChannel.detect(fileExists: context.fileExists)
        let checker = UpdateChecker(fetcher: context.httpFetcher, now: context.now)
        guard let latest = waitFor({ await checker.check(channel: channel) }) else {
            throw CLIError.runtime("could not read the latest version")
        }
        try? UpdateFiles.writeCheck(latest, environment: environment)
        if check {
            try report(latest, context: context)
            return
        }
        guard let prefix = InstallChannel.brewPrefix(fileExists: context.fileExists) else {
            throw CLIError.runtime("not installed with Homebrew, download \(UpdateChecker.releasePage(latest.latest))")
        }
        guard latest.updateAvailable else {
            context.stdout.line("tickler \(ReleaseVersion.current) is up to date")
            return
        }
        try upgrade(to: latest.latest, prefix: prefix, environment: environment, context: context, needsRelaunch: &needsRelaunch)
    }

    private func report(_ latest: UpdateCheck, context: CLIContext) throws {
        let current = ReleaseVersion.current
        if json {
            let page = UpdateChecker.releasePage(latest.latest).absoluteString
            try context.stdout.line(context.encodeJSON(UpdateCheckJSON(
                channel: latest.channel, current: current, latest: latest.latest, releaseURL: page, updateAvailable: latest.updateAvailable
            )))
        } else if latest.updateAvailable {
            context.stdout.line("tickler \(latest.latest) is available (current \(current)): run tickler upgrade")
        } else {
            context.stdout.line("tickler \(current) is up to date")
        }
        if latest.updateAvailable {
            throw CLIError.exit(10)
        }
    }

    private func upgrade(
        to target: ReleaseVersion, prefix: String, environment: [String: String], context: CLIContext, needsRelaunch: inout Bool
    ) throws {
        let skill = ClaudeSkill.file(in: ClaudeSkill.directory(environment: environment))
        let upgrader = Upgrader(
            runner: context.upgradeRunner,
            brewPrefix: prefix,
            skillInstalled: context.fileExists(skill.resolvingSymlinksInPath().path),
            relaunch: relaunch,
            environment: environment,
            now: context.now,
            applicationExists: context.fileExists,
            log: { [stderr = context.stderr] in stderr.line($0) }
        )
        let outcome = waitFor { await Result { try await upgrader.run(target: target) } }
        let result: UpgradeResult
        do {
            result = try outcome.get()
        } catch {
            // Only a lock that could not be opened leaves the app closed; any later error came after the Upgrader's own open.
            if case UpgradeError.lockUnavailable = error {} else {
                needsRelaunch = false
            }
            throw CLIError.runtime(String(describing: error))
        }
        needsRelaunch = false
        if json {
            try context.stdout.line(context.encodeJSON(result))
        }
        guard result.ok else {
            if json {
                throw CLIError.exit(1)
            }
            // The reason is already on stderr (the Upgrader's log); upgrade.log is only written when the app runs this.
            throw CLIError.runtime("upgrade failed at \(result.step ?? "unknown")")
        }
        if !json {
            context.stdout.line("upgraded to \(target)")
        }
    }
}

private extension Result where Failure == Error {
    init(_ body: () async throws -> Success) async {
        do {
            self = try await .success(body())
        } catch {
            self = .failure(error)
        }
    }
}
