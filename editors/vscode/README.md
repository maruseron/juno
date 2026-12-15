# Juno Language Support for VS Code

This extension associates `.juno` files with Juno and provides TextMate syntax highlighting,
comment toggling, bracket matching, and quote/bracket insertion behavior. It has no language
server; checks come from the `juno` command.

## Try it from a source checkout

From the repository root, launch an Extension Development Host:

```sh
code --extensionDevelopmentPath=editors/vscode sample_scripts
```

Open `swap_to_dx11.juno` or any other script to see the highlighting.

## Grammar tests

The grammar is tested with Node:

```sh
cd editors/vscode
npm test
```

The grammar is a lightweight editor grammar, not a second scanner. It follows the keywords,
types, and built-in steps in [docs/language.md](../../docs/language.md).
