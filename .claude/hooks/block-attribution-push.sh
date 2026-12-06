#!/bin/bash
# PreToolUse(Bash): enforce commit rules and block pushes.
#  - no `git push`
#  - commit message must not mention Claude/Anthropic (any case)
#  - commit message must start with an allowed type prefix: "<type>: " or "<type>(scope): "
cmd=$(jq -r '.tool_input.command // empty')

TYPES='fix|add|remove|refactor|style|optimize|feat|docs|test|chore|perf|ci|update|rename|move|revert|build'

if printf '%s' "$cmd" | grep -qE '(^|[;&|[:space:]])git[[:space:]]+([^;&|]*[[:space:]])?push([[:space:]]|$)'; then
  echo "Blocked: no git push without an explicit request from the user." >&2
  exit 2
fi

if printf '%s' "$cmd" | grep -qE 'git[[:space:]]+([^;&|]*[[:space:]])?commit([[:space:]]|$)'; then
  # message portion = everything from the first -m / --message onward
  msg=$(printf '%s' "$cmd" | perl -0777 -ne 'print $1 if /(?:^|\s)(?:-[a-zA-Z]*m|--message[= ])(.*)$/s')

  if [ -n "$msg" ]; then
    if printf '%s' "$msg" | grep -qiE 'claude|anthropic|Co-Authored-By|Generated with'; then
      echo "Blocked: commit message must not mention Claude/Anthropic or carry Co-Authored-By/Generated-with trailers." >&2
      exit 2
    fi
    first=$(printf '%s' "$msg" | perl -0777 -ne '
      s/^\s*["\x27]?//; s/^\$\(cat\s+<<-?\s*\\?["\x27]?\w+["\x27]?\s*//; s/^\s*["\x27]?//;
      print $1 if /^(\w+)(?:\([^)]*\))?!?:\s/')
    if ! printf '%s' "$first" | grep -qxE "$TYPES"; then
      echo "Blocked: commit message must start with '<type>: ' where type is one of: ${TYPES//|/, } (single-line, e.g. 'fix: handle empty graph')." >&2
      exit 2
    fi

    # at most two lines of message text, from a single -m
    nlines=$(CMD="$cmd" perl -e '
      my $c = $ENV{CMD};
      my $n = () = $c =~ /(?:^|\s)-[a-zA-Z]*m(?=[\s"\x27])/g;
      if ($n > 1) { print 99; exit }
      my $body;
      if ($c =~ /-m\s*"\$\(cat\s+<<-?\s*\\?["\x27]?(\w+)["\x27]?[ \t]*\n(.*?)\n[ \t]*\1[ \t]*\n/s) { $body = $2 }
      elsif ($c =~ /-m\s*"((?:[^"\\]|\\.)*)"/s) { $body = $1 }
      elsif ($c =~ /-m\s*\x27([^\x27]*)\x27/s) { $body = $1 }
      else { print 0; exit }
      my @l = grep { /\S/ } split /\n/, $body;
      print scalar @l;')
    if [ "${nlines:-0}" -gt 2 ]; then
      echo "Blocked: commit message must be at most two lines in a single -m (got ${nlines}). Shorten it." >&2
      exit 2
    fi
  fi
fi

exit 0
