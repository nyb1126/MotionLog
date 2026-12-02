from pathlib import Path
import sys

from tree_sitter import Language, Parser
import tree_sitter_swift

root = Path(__file__).resolve().parent.parent
parser = Parser(Language(tree_sitter_swift.language()))
failures = []

for base in ("MotionLog", "MotionLogTests", "MotionLogUITests"):
    for path in sorted((root / base).rglob("*.swift")):
        source = path.read_bytes()
        tree = parser.parse(source)
        if tree.root_node.has_error:
            errors = []
            stack = [tree.root_node]
            while stack:
                node = stack.pop()
                if node.type == "ERROR" or node.is_missing:
                    row, column = node.start_point
                    errors.append(f"{row + 1}:{column + 1} {node.type}")
                stack.extend(node.children)
            failures.append(f"{path.relative_to(root)}: {', '.join(errors[:8])}")

if failures:
    print("Swift syntax parse failed:")
    print("\n".join(failures))
    sys.exit(1)

count = sum(1 for base in ("MotionLog", "MotionLogTests", "MotionLogUITests") for _ in (root / base).rglob("*.swift"))
print(f"Tree-sitter Swift syntax parse passed: {count} files")
