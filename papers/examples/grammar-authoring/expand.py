"""Test adapter for three builder expressions. No input parsing at build time."""
import ast
from pathlib import Path

# Python @ and * associate left at the same rank, above |. Check the three
# local declarations before using that same grouping for this one grammar.
operators = [
    ('*>', 650, '@', ast.MatMult, 'before'),
    ('<*', 650, '*', ast.Mult, 'after'),
    ('<|>', 600, '|', ast.BitOr, 'either'),
]
names = {kind: name for _, _, _, kind, name in operators}


def render(node):
    if isinstance(node, ast.Name):
        return node.id
    if isinstance(node, ast.BinOp):
        return f'{names[type(node.op)]}({render(node.left)}, {render(node.right)})'
    if (isinstance(node, ast.Call) and isinstance(node.func, ast.Name)
            and node.func.id == 'trying' and len(node.args) == 1 and not node.keywords):
        return f'trying({render(node.args[0])})'
    raise ValueError(ast.dump(node))


text = Path(__file__).with_name('Heads.cod.in').read_text()
for op, rank, _, _, name in operators:
    header = f'infix left {rank} ({op})\n'
    if text.count(header) != 1 or text.count(f'func ({op})(') != 1:
        raise ValueError(op)
    text = text.replace(header, '').replace(f'func ({op})(', f'func {name}(')
for line in text.splitlines():
    if not any(op in line for op, *_ in operators):
        print(line)
        continue
    prefix, expr = line.rstrip(';').split(' = ') if ' = ' in line else ('    return', line.strip().removeprefix('return '))
    for op, _, token, _, _ in operators:
        expr = expr.replace(op, token)
    result = render(ast.parse(expr, mode='eval').body)
    print(prefix + (' ' if prefix == '    return' else ' = ') + result + (';' if line.endswith(';') else ''))
