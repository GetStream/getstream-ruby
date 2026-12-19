# GetStream Ruby SDK

Official Ruby server-side SDK for Stream Chat, Video, Activity Feeds and Moderation.

## Installation

Add this line to your application's Gemfile:

```ruby
gem 'getstream-ruby'
```

And then execute:

```bash
$ bundle install
```

Or install it yourself as:

```bash
$ gem install getstream-ruby
```

## Current version

**v13** is the current major version of the `getstream-ruby` gem. The latest release is on the [releases page](https://github.com/GetStream/getstream-ruby/releases). Docs: [Chat](https://getstream.io/chat/docs/ruby/), [Video](https://getstream.io/video/docs/api/), [Feeds](https://getstream.io/activity-feeds/docs/ruby/) and [Moderation](https://getstream.io/moderation/docs/ruby/).

## Build with AI coding agents

Stream's [agent skills](https://getstream.io/agent-skills/docs/installation/) give AI coding agents such as Claude Code, Cursor and Codex current knowledge of Stream's SDKs and docs. Install the Stream CLI and the skills:

```bash
curl -fsSL https://getstream.io/cli.sh | bash
getstream init
```

Then ask the `/stream` skill, for example:

```
/stream how do I create a user token with the Ruby SDK?
```

To let your agent look up Stream API endpoints and query your Stream apps, add [Stream's MCP server](https://getstream.io/cli/docs/mcp/). In Claude Code:

```bash
claude mcp add --transport http stream https://mcp.getstream.io/mcp
```

## Upgrading from v12?

See [v12 → v13](MIGRATION_v12_to_v13.md). HTTP JSON is unchanged. `stop_campaign`, `commit_message`, and `get_activity` changed arguments. Named enum fields are still strings.

## Migrating from stream-chat-ruby?

If you are currently using [`stream-chat-ruby`](https://github.com/GetStream/stream-chat-ruby), we have a detailed migration guide with side-by-side code examples for common Chat use cases. See the [Migration Guide](docs/migration-from-stream-chat-ruby/README.md).

✨ With an AI coding agent, the `/stream-backend` skill ports your integration call by call: it inventories every legacy call site, keeps behavior identical where it can, and lists by file and line the calls that change or need your decision, for you to review before you ship. It comes with the [agent skills](#build-with-ai-coding-agents). See [stream-backend](https://github.com/GetStream/agent-skills/tree/main/skills/stream-backend).

## Configuration

### Method 1: Manual (Highest Priority)

```ruby
require 'getstream_ruby'

client = GetStreamRuby.manual(
  api_key: "your_api_key",
  api_secret: "your_api_secret",
  # Optional HTTP tuning for keep-alive / connection reuse
  connection_keep_alive: true,
  # Optional: bring your own Faraday adapter (default is Faraday.default_adapter)
  faraday_adapter: :net_http,
  faraday_adapter_options: {
    # adapter-specific options
  }
)
```

You can also set these via environment variables:

```bash
STREAM_CONNECTION_KEEP_ALIVE=true
STREAM_FARADAY_ADAPTER=net_http
```

### Method 2: .env File

Create a `.env` file in your project root:

```bash
# Copy the example file
cp env.example .env

# Edit .env with your actual credentials
STREAM_API_KEY=your_api_key
STREAM_API_SECRET=your_api_secret
```

```ruby
require 'getstream_ruby'

# Uses .env file automatically
client = GetStreamRuby.env
# or
client = GetStreamRuby.client  # defaults to .env
```

### Method 3: Environment Variables

```bash
export STREAM_API_KEY=your_api_key
export STREAM_API_SECRET=your_api_secret
```

```ruby
require 'getstream_ruby'

client = GetStreamRuby.env_vars
```

## Usage

### Basic Setup

```ruby
# Create a client instance
client = GetStreamRuby.client

# Or create with custom configuration
client = GetStreamRuby::Client.new(config)
```

### User Tokens

Frontend SDKs authenticate with a user token your backend signs:

```ruby
token = client.create_token('alice')

# Expires an hour from now, and carries extra claims
token = client.create_token('alice', expiration: 3600, role: 'admin')
```

`expiration` is a duration in seconds; omit it for a token that does not expire.

### Feed Operations

#### Create a Feed

```ruby
# Create a user feed
feed_response = client.feed.create("user", "123", {
  name: "John Doe",
  email: "john@example.com"
})
```

#### Add Activity to Feed

```ruby
# Add an activity
activity_response = client.feed.add_activity("user", "123", {
  actor: "user:123",
  verb: "post",
  object: "post:456",
  message: "Hello, world!",
  published: Time.now.iso8601
})
```

#### Get Feed Activities

```ruby
# Get activities from a feed
activities = client.feed.get_activities("user", "123", {
  limit: 10,
  offset: 0
})
```

#### Follow/Unfollow Feeds

```ruby
# Follow another user
follow_response = client.feed.follow("user:123", "user:456", {
  activity_copy_limit: 5
})

# Unfollow a user
unfollow_response = client.feed.unfollow("user:123", "user:456")
```

### Moderate content

Stream Moderation is a standalone product: it checks content from any app, such as posts, comments, profiles or reviews, and does not need Stream Chat. Send the content with your own `entity_type` and the key of a [policy](https://getstream.io/moderation/docs/ruby/configuration/policies/) you created in the dashboard:

```ruby
response = client.moderation.check(
  GetStream::Generated::Models::CheckRequest.new(
    entity_type: 'forum:post', # your own content type
    entity_id: 'post-123',
    entity_creator_id: 'user-42',
    config_key: 'custom:my-policy',
    moderation_payload: GetStream::Generated::Models::ModerationPayload.new(
      texts: ['I will hurt you, you idiot']
    )
  )
)

# "keep", "flag" (needs review) or "remove"
if response.recommended_action != 'keep'
  # hide or hold the post; it is also in the review queue on the dashboard
end
```

See the [Moderation getting started guide](https://getstream.io/moderation/docs/ruby/) and the [Check API docs](https://getstream.io/moderation/docs/ruby/content-moderation/check/).

## Error Handling

The SDK provides specific error classes for different types of errors:

```ruby
begin
  client.feed.create("user", "123")
rescue GetStreamRuby::AuthenticationError => e
  puts "Authentication failed: #{e.message}"
rescue GetStreamRuby::ValidationError => e
  puts "Validation error: #{e.message}"
rescue GetStreamRuby::APIError => e
  puts "API error: #{e.message}"
end
```

## Retries

Retries are opt-in via `retry_config:` and disabled by default (the client makes exactly one attempt; errors surface unchanged). When enabled, only `GET`/`HEAD` requests are retried, and only when they fail with HTTP 429 (unless the error is marked `unrecoverable`) or a transport-level error (connection reset, timeout, DNS failure, TLS handshake failure). Writes, 5xx responses, and other 4xx responses are never retried.

```ruby
client = GetStreamRuby::Client.new(
  api_key: '...', api_secret: '...',
  retry_config: GetStreamRuby::RetryConfig.new(enabled: true, max_attempts: 3, max_backoff: 30.0)
)
```

`max_attempts` caps the total number of attempts (default 3). `max_backoff` caps the wait between attempts (default 30.0 seconds). A 429 with a `Retry-After` header waits exactly that long, clamped to `max_backoff`, with no jitter. Otherwise the wait is full jitter: a random delay between 0 and `min(max_backoff, 2**attempt)` seconds.

## Logging

Pass a stdlib `Logger` via `logger:` to get structured, single-line log events. With no `logger:`, the SDK produces zero output; the SDK never sets the logger's level either, that's the caller's call.

```ruby
require 'logger'

client = GetStreamRuby.manual(
  api_key: "your_api_key",
  api_secret: "your_api_secret",
  logger: Logger.new($stdout)
)
```

Four events are emitted:

- `client.initialized` (INFO, once at construction): SDK version and the effective client config (pool size, timeouts, gzip, whether a custom `http_client`/`log_bodies` is set).
- `http.request.sent` (DEBUG, before each request).
- `http.response.received` (DEBUG, after any response including 4xx/5xx — those are just data, not a failure).
- `http.request.failed` (ERROR, transport failure only: no HTTP response was received at all, e.g. connection reset, timeout, DNS failure, TLS handshake failure). When [retries](#retries) are enabled, each retried attempt also emits `http.request.failed` at DEBUG with a `retry.attempt` field (1-indexed) before its backoff sleep; a 429 retry omits `error.type` (the paired `http.response.received` already recorded the status), a transport-error retry includes it.

Query values for `api_key`/`api_secret`/`token` are always redacted to `<redacted>`, and the same keys are redacted (shallowly, top-level only) in JSON body logging. No headers are ever logged. Request/response bodies are not logged by default; pass `log_bodies: true` to opt in (values for the keys above are still redacted). Enabling it emits one WARN at construction as a reminder that your logs will now contain body content.

## Development

### Quick Start

```bash
# Clone the repository
git clone https://github.com/getstream/getstream-ruby.git
cd getstream-ruby

# Setup development environment
make dev-setup

# Run all checks
make dev-check
```

### Project Structure

```
getstream_ruby/
├── lib/getstream_ruby/          # Main SDK code
├── spec/                        # Test files
│   ├── integration/             # Integration tests
│   └── *.rb                     # Unit tests
├── .github/workflows/           # CI/CD workflows
├── .rubocop.yml                 # Code style configuration
├── .env.example                 # Environment template
├── Makefile                     # Development commands
├── Rakefile                     # Ruby task runner
└── Gemfile                      # Dependencies
```

### Development Commands

This project includes a simple Makefile with essential commands:

#### Setup & Installation
```bash
make install          # Install dependencies
make setup            # Setup development environment
make dev-setup        # Complete development setup
```

#### Testing
```bash
make test             # Run unit tests only
make test-integration # Run integration tests only
make test-all         # Run all tests (unit + integration)
```

Anything under `spec/integration/` talks to a live Stream app and needs credentials.
`make test` excludes that directory and needs none.

CI follows the same split:

| When | What runs | Gates |
| --- | --- | --- |
| Pull request | `make test`, `format-check`, `lint`, `security` | `🧪 Tests`, once it is required on `master` |
| Daily at 11:00 UTC | `spec/integration/` | no, a red run opens an issue |
| Release PR merged | nothing on the default branch, the unit lane on `N.x` | `N.x` only |

`master` has no branch protection yet. `🧪 Tests` is the single check to require there,
alongside `👮 Conventional PR title`.

A Release PR skips the unit lane and `🧪 Tests` still reports satisfied: release-please
only bumps the version and rewrites the changelog. Its runs are created held at
`action_required` until someone clicks **Approve and run**, because release-please opens
the PR with `GITHUB_TOKEN`. The skip only applies while the diff is nothing but what release-please writes, down to the version line in each version file, so a code or dependency change pushed onto a Release PR by hand runs the unit lane like any other PR.

#### Code Quality
```bash
make format           # Auto-format code with RuboCop
make format-check     # Check formatting (CI-friendly)
make lint             # Run RuboCop linter
make security         # Run security audit
make dev-check        # Run all development checks
```

#### Utilities
```bash
make clean            # Clean up generated files
make console          # Start IRB console with SDK loaded
make version          # Show current version
make help             # Show all available commands
```

### Environment Setup

1. **Copy environment template:**
   ```bash
   cp .env.example .env
   ```

2. **Edit `.env` with your GetStream credentials:**
   ```bash
   STREAM_API_KEY=your_api_key
   STREAM_API_SECRET=your_api_secret
   ```

3. **Run tests:**
   ```bash
   make test-all
   ```

### Ruby & Bundler Compatibility

This project supports Ruby 2.6+ and uses the default bundler version for simplicity.

**Requirements:**
- Ruby 2.6.0+ (see `.ruby-version`)
- Bundler (latest compatible version)

### Code Style

This project uses RuboCop for code style enforcement. The configuration is in `.rubocop.yml`.

- **Auto-fix issues:** `make format-fix`
- **Check style:** `make format-check`
- **View all issues:** `make lint`

### Development Tools

The project includes several development tools configured and ready to use:

- **RuboCop** - Code style and quality enforcement
- **RSpec** - Testing framework
- **SimpleCov** - Code coverage reporting
- **YARD** - Documentation generation
- **Bundler Audit** - Security vulnerability scanning
- **WebMock** - HTTP request mocking (disabled for integration tests)

### Available Makefile Commands

Run `make help` to see all available commands, or check the sections above for categorized commands.

### Integration Tests

Integration tests require valid GetStream API credentials. They test real API interactions:

```bash
# Run integration tests (requires .env file)
make test-integration

# Run specific integration test
bundle exec rspec spec/integration/feed_integration_spec.rb
bundle exec rspec spec/integration/moderation_integration_spec.rb
```

### CI/CD

The project includes simple GitHub Actions workflows:

- **CI Pipeline:** Runs on every push and pull request
  - Unit tests
  - Code formatting checks
  - Security audit
  - Integration tests (on master/main branches only)

- **Release Pipeline:** Manual releases via git tags
  - Create a tag: `git tag v1.0.0 && git push origin v1.0.0`
  - Automated gem build and release

- **Pre-releasee Pipeline:** Create a pre-release to trigger the workflow
  - Push a tag (e.g. `1.0.0.beta.1`), then go to **GitHub Releases -> Draft a new release**, select the tag, check **"Set as a pre-release"**, and publish. The CI job will trigger automatically and publish the package.

#### GitHub Environment Variables

To enable integration tests in CI, configure these GitHub repository settings:

1. **Create a "ci" environment:**
   - Go to Settings → Environments
   - Click "New environment"
   - Name it "ci"

2. **Configure environment variables:**
   - In the "ci" environment, go to Environment variables
   - Add: `STREAM_API_KEY` = your GetStream API key

3. **Configure environment secrets:**
   - In the "ci" environment, go to Environment secrets
   - Add: `STREAM_API_SECRET` = your GetStream API secret

### Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feature-name`
3. Make your changes
4. Run tests: `make dev-check`
5. Commit with conventional messages: `git commit -m "feat: add new feature"`
6. Push and create a pull request

**Commit Message Format:**
- `feat:` - New features
- `fix:` - Bug fixes
- `docs:` - Documentation changes
- `style:` - Code style changes
- `refactor:` - Code refactoring
- `test:` - Test changes
- `chore:` - Maintenance tasks

## Contributing

Bug reports and pull requests are welcome on GitHub at https://github.com/getstream/getstream-ruby.

## Regeneration

The client regenerates itself on every chat production release:

1. chat attaches its `openapi` generator to the release and publishes the matching `openapi-vX` spec release in [protocol](https://github.com/GetStream/protocol).
2. protocol notifies this repo, and the **Regenerate** workflow opens one PR from `regen/auto`, titled `feat: regenerate client from openapi-vX`. Its `BEGIN_COMMIT_OVERRIDE` block lists the changelog lines.
3. Once the required checks pass and the **Regen integration** run passes on the PR's head commit, the PR merges itself, and release-please adds those lines to the Release PR. Merging the Release PR ships, as described below.

A regen PR waits for a human when its changelog carries a `BREAKING CHANGE:` footer, when the `Breaking changes check` finds an approved breaking change in the new spec, or when a required check fails. For each approved breaking change with wire lines or `getstream-ruby` sdk lines, the regen writes `BREAKING CHANGE:` footers from the lines chat allowlisted and titles the PR `feat!:`, so the check passes and the PR only waits for a human to merge it. A ticket chat approved for getstream-go only has no Ruby lines, so the check fails until a human names it in the PR body, also on a `feat!:` PR. Because Ruby callers pass arguments by position and name classes directly, the `Breaking changes check` also compares the public methods and classes of every PR, hand-written ones included, against its base, and fails on each removed method or class and each method whose arguments moved, unless the title has `!` or the PR is labelled `sdk-not-breaking`. A regen PR can fail this comparison too, when a generator change alone breaks a caller; it then waits for a human, who handles it as one of the breaking-change cases below. Only `getstream-sdk-bot` can push to `regen/**`.

### Manual cases

- **Regenerate now:** run **Regenerate** from the Actions tab with an `openapi-vX` tag, or leave it empty for the latest. Locally, `SPEC_TAG=openapi-vX ./generate.sh` does the same with the generator built from a `../chat` checkout at that tag.
- **A breaking change that breaks this SDK:** when the regen titled the PR `feat!:`, review its footers. It moves on to each newer spec until you rename the PR or edit its body, which keeps it on the spec you judged. Otherwise add `!` to the PR title, and before `END_COMMIT_OVERRIDE` add a blank line and `BREAKING CHANGE: <what breaks for customers>`. Then merge it yourself in a breaking-change window, with a `MIGRATION_vX_to_vY.md` guide.
- **An approved breaking change that does not break this SDK:** label the PR `sdk-not-breaking` and name each ticket the check lists in the PR body. When the regen titled it `feat!:`, also drop the `!` and delete the entries that carry a `BREAKING CHANGE:` footer. The next Regenerate run merges it, daily at 06:23 UTC or when you start one.
- **Failed integration tests:** the tests share their Stream app with other SDKs' CI, so the Regenerate run reruns a red or cancelled **Regen integration** run by itself for up to three attempts, and merges the PR when one passes. If the third attempt is red too, it pings the group once, and again each day at 06:23 UTC while the PR waits: fix the cause or rerun it again; a pass merges the PR. If no run started for the PR's head commit, start **Regen integration** on `regen/auto` from the Actions tab.
- **Rewrite a changelog line:** edit the `BEGIN_COMMIT_OVERRIDE` block in the merged PR's body, then run the **Release** workflow to rebuild the Release PR. Keep ticket IDs out of PR titles, because a title becomes a changelog line.

## Release Process

Releases are driven by [release-please](https://github.com/googleapis/release-please).

- Merge PRs to `master` with conventional-commit titles, using **Squash and merge**. The
  title becomes the commit subject and decides the next version: `feat:` is a minor,
  `fix:` and `perf:` are a patch, `feat!:` or `<type>(scope)!:` is a major. Other types
  (`chore`, `ci`, `docs`, `test`, `refactor`) ship nothing.
- Squashing is a convention here, not yet enforced. The repo still has
  `allow_merge_commit: true`, `allow_rebase_merge: true` and
  `squash_merge_commit_title: COMMIT_OR_PR_TITLE`, and until someone with admin sets
  those to `false`, `false` and `PR_TITLE` (as getstream-go has), two things silently
  skip a release: a merge commit, whose subject is not conventional and whose body only
  yields a plain `feat:`/`fix:` prefix, never `feat!:`; and a single-commit PR, which
  squashes to that commit's subject rather than the PR title. `pr_title.yml` only checks
  the PR title field, so it passes in both cases.
- release-please keeps a Release PR open with the version bump in
  `lib/getstream_ruby/version.rb` and `CHANGELOG.md`. It is opened by
  `github-actions[bot]`, so approve it and run its held checks like any other PR. Never
  edit the version by hand.
- Merging the Release PR creates the tag and the GitHub Release on that merge commit and pushes the gem to RubyGems, with no further test run: the Release PR adds only the version bump and changelog to an already-tested `master`. A hotfix release from `N.x` runs the unit lane first, since its commits were pushed without a PR. A tag, a GitHub Release and a gem push cannot be withdrawn, a failed push can be retried.

If the release job fails after the Release PR merged, the release stays pending and every
later push to `master` logs a warning naming the commit to go back to, rather than
failing. Recovery in both that case and a failed gem push is "Re-run failed jobs" on the
run for that merge commit. Once GitHub has retired the run, dispatch `Release` from `master`
with `publish_tag` set to the tag (for example `v12.1.1`), which builds and pushes that
tag without touching release-please.

To force a specific version, type `Release-As: X.Y.Z` in the commit message box of the
squash dialog when merging a PR; the PR description is not copied there. To hotfix while
`master` carries unreleased work, branch `N.x` from the last tag, cherry-pick the fix,
and merge the Release PR that release-please opens against that branch.

`last-release-sha` in `release-please-config.json` is temporary. `v12.1.0` sits on a bump
commit the previous workflow created off-branch and never pushed, so release-please
cannot reach it by walking `master` and would otherwise treat the whole history as
unreleased. Delete the key once a release-please-created release exists on `master`; the
walk stops at that release commit before it reaches the pin.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
