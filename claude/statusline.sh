#!/bin/sh
# Claude Code status line: project name, git branch, model and effort level, context window usage
# (current / max, percentage) and session cost. Claude Code passes the session as JSON on stdin. All number
# formatting happens in jq, so the output doesn't depend on the locale's decimal separator. The
# colors are the basic ANSI ones, so the terminal's palette keeps them readable in light and dark
# themes.
input=$(cat)
dir=$(printf '%s' "$input" | jq -r '.workspace.current_dir // .cwd')

# The branch name, or the short commit hash on a detached HEAD; empty outside a git repository.
branch=$(git -C "$dir" --no-optional-locks branch --show-current 2>/dev/null)
if [ -z "$branch" ]; then
  branch=$(git -C "$dir" --no-optional-locks rev-parse --short HEAD 2>/dev/null)
fi

printf '%s' "$input" | jq -r --arg branch "$branch" '
  def color($code): "\u001b[\($code)m\(.)\u001b[0m";
  def tokens:
    if . >= 1000000 then "\(. / 100000 | floor / 10)M"
    elif . >= 1000 then "\(. / 100 | floor / 10)k"
    else tostring end;
  def usd: . * 100 | round | "$\(. / 100 | floor).\(. % 100 | tostring | if length < 2 then "0" + . else . end)";

  .context_window as $ctx
  # current_usage is null before the first API call and right after /compact.
  | ($ctx.current_usage
      | if . then .input_tokens + .cache_creation_input_tokens + .cache_read_input_tokens else null end) as $used
  | (if $used then
       ($used * 100 / $ctx.context_window_size | round) as $pct
       | (if $pct < 50 then ["🟢", "32"] elif $pct < 80 then ["🟡", "33"] else ["🔴", "31"] end) as [$dot, $code]
       | "\($dot) " + ("\($used | tokens) / \($ctx.context_window_size | tokens) (\($pct)%)" | color($code))
     else
       "⚪ " + ("– / \($ctx.context_window_size | tokens)" | color("2"))
     end) as $context
  | [ "📁 " + (.workspace.project_dir // .cwd | split("/") | last | color("1;36")),
      (if $branch != "" then "🌿 " + ($branch | color("34")) else empty end),
      (.effort.level as $effort
        | .model.display_name // .model.id // empty
        | "🤖 \(color("1"))\(if $effort then " · \($effort)" else "" end)"),
      $context,
      "💰 " + (.cost.total_cost_usd // 0 | usd | color("35")) ]
  | join(" │ " | color("2"))
'
