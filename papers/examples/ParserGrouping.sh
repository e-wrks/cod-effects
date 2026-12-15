#!/usr/bin/env bash
# Observe grouping in the parser's diagnostics and in the Boolean action tree.
set -euo pipefail
repo=$(realpath "${1:?supply the cod-seed repository}")
booter=$(realpath "${2:-$repo/build/checked/bin/cod-booter}")
rev=0394eb64cc8628640fe8241e5b6e50d485c1c99a
base=workloads/level-3/declarative
export PATH="$repo/.deps/llvm/bin:$PATH"
ulimit -s 65536
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
cd "$work"
for file in Alternatives.cod Branches.cod Grouping.hs; do
    git -C "$repo" show "$rev:$base/$file" > "$file"
done

ghc -v0 -O0 -Wall -Werror -package megaparsec-9.8.3 -outputdir ghc Grouping.hs -o grouping
./grouping > reference
diff -u <(printf '%s\n' '(1,1,"r")' '(1,1,"r")' '(1,2,"!")') reference

# Keep the original three rules, visits, view and session. Vary only how the
# actions are composed. Record cursor, failure offset and sole expected token.
sed -e 's/attempt, choice_of_three,/attempt, ordered_choice, choice_of_three,/' \
    -e '/^    action pair =/,$d' Branches.cod > setup
sed -n '/^    own region run:ParseRun/,/^    effect @input_rule = outer;/p' Branches.cod > session
cat > observe <<'COD'
    assert outer.visits == 3:UInt64;
    assert run.session.outcome == (ConsumedFailure:ParseOutcome);
    behave @print(run.session.state.offset);
    behave @print(run.issue.offset);
    if (only_token(run.issue, 114:UInt8)) return 114:UInt64;
    assert only_token(run.issue, 33:UInt8);
    return 33:UInt64
}
behave @print(trial(1,2,3));
COD

check() {
    local variant=$1 row=$2
    "$booter" --check-declarations "$variant.cod"
    "$booter" --run "$variant.cod" > result
    awk 'NR==1 { c=$1 } NR==2 { f=$1 }
         END { if (NR!=3) exit 1
               printf "(%d,%d,\"%c\")\n", c, f, $1 }' result > observed
    diff -u <(sed -n "${row}p" reference) observed
    printf '%s %s\n' "$variant" "$(cat observed)"
}

{
    cat setup
    echo '    action parser = (first <|> second) <|> last;'
    cat session
    echo '    parser():void;'
    cat observe
} > Left.cod
check Left 2

sed 's/(first <|> second) <|> last/first <|> (second <|> last)/' Left.cod > Right.cod
grep -Fq 'first <|> (second <|> last)' Right.cod
check Right 2

{
    cat setup
    echo '    action pair = second <|> last;'
    echo '    action parser = first <|> pair;'
    cat session
    echo '    parser():void;'
    cat observe
} > Shared.cod
# The action tree associates right. One shared checkpoint still folds left.
check Shared 2

{
    cat setup
    echo '    action pair = second <|> last;'
    cat session
    echo '    ordered_choice(() => {{ step(a) }}, () => {{ pair():void }}, run.session, run.issue);'
    cat observe
} > Separate.cod
# The outer choice observes a complete failure from the pair.
check Separate 3
