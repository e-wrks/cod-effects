// Two placement tests adapted from winnow 1.0.5's cut_err and JSON examples.
// Complete ASCII input. The reported position is the parse_next cursor.
use winnow::ascii::digit1;
use winnow::combinator::{alt, cut_err, eof, opt, preceded, repeat, separated, terminated};
use winnow::error::ErrMode;
use winnow::stream::Partial;
use winnow::token::{one_of, rest};
use winnow::{ModalResult, Parser};

fn signed(s: &mut &str) -> ModalResult<()> {
    preceded(one_of(['+', '-']), cut_err(digit1)).void().parse_next(s)
}

fn array(s: &mut &str) -> ModalResult<()> {
    // The separator and its following item can be retried together.
    let items = separated(0.., digit1, ',').map(|_: Vec<&str>| ());
    preceded('[', cut_err(terminated(items, ']'))).parse_next(s)
}

fn precise(s: &mut &str) -> ModalResult<()> {
    '['.parse_next(s)?;
    if opt(']').parse_next(s)?.is_none() {
        cut_err(digit1).parse_next(s)?;
        let _: () = repeat(0.., preceded(',', cut_err(digit1))).parse_next(s)?;
        cut_err(']').parse_next(s)?;
    }
    Ok(())
}

// Try a permissive sibling. A selected zero-length result could also be a success,
// so record which rule ran separately from the final position.
fn check<'s>(rule: impl Parser<&'s str, (), ErrMode<winnow::error::ContextError>>,
             mut s: &'s str, expected: (&str, usize)) {
    let start = s;
    let result = alt((rule.value("rule"), rest.value("raw"))).parse_next(&mut s);
    let outcome = match result {
        Ok(tag) => tag,
        Err(ErrMode::Cut(_)) => "cut",
        other => panic!("{other:?}"),
    };
    let answer = (outcome, start.len() - s.len());
    assert_eq!(answer, expected, "{start:?}");
    println!("{start:?} {answer:?}");
}

fn main() {
    check(preceded('+', digit1).void(), "+", ("raw", 1));
    check(signed, "+", ("cut", 1));
    check(signed, "-10", ("rule", 3));
    check(signed, "abc", ("raw", 3));
    check(terminated(signed, eof), "+1x", ("raw", 3));
    check(preceded('+', cut_err(terminated(digit1, eof))).void(), "+1x", ("cut", 2));
    for parser in [array, precise] {
        check(parser, "[]", ("rule", 2));
        check(parser, "[1,2]", ("rule", 5));
        check(parser, "[1", ("cut", 2));
    }
    check(array, "[1,]", ("cut", 2));
    check(precise, "[1,]", ("cut", 3));

    let mut open = Partial::new("+");
    let result: ModalResult<&str> = preceded('+', cut_err(digit1)).parse_next(&mut open);
    assert!(matches!(result, Err(ErrMode::Incomplete(_))));
}
