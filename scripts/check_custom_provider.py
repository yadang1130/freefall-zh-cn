#!/usr/bin/env python3
"""Check the custom-provider extension points, optionally in a merge preview."""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CHECKS = {
    "app/Sources/FreefallCore/CustomProvider.swift": ["struct CustomProviderProfile", "enum CustomProviderStore"],
    "app/Sources/FreefallCore/BrainLaunch.swift": [
        "availableProviders", "FREEFALL_OPENAI_COMPATIBLE_BASE_URL", "FREEFALL_OPENAI_COMPATIBLE_API_FORMAT",
    ],
    "app/Sources/FreefallClient/BrainProcess.swift": ["providerName: String?", "customProfile != selectedProfile"],
    "app/Sources/FreefallApp/AppState.swift": ["saveCustomProvider", "deleteCustomProvider", "providerName: self.provider"],
    "app/Sources/FreefallApp/SettingsView.swift": ["Custom providers", "CustomProviderEditor"],
    "app/Sources/FreefallApp/CustomProviderEditor.swift": ["KeychainStore.save", "CustomProviderAPI.models", "CustomProviderAPI.test"],
    "app/Sources/FreefallApp/CustomProviderAPI.swift": ["/models", "/chat/completions", "/responses"],
    "src/freefall/config.py": ["openai_compatible_api_format", "chat-completions", "responses"],
    "src/freefall/providers/openai_compatible.py": ["config.openai_compatible_api_format == \"responses\""],
    "src/freefall/providers/openai_responses.py": ["def create_compatible"],
    "app/Tests/FreefallCoreTests/BrainLaunchTests.swift": ["customProviderProfilesPersistWithoutSecretsAndReachOnlyTheirBrain"],
    "tests/test_providers.py": ["test_openai_compatible_responses_format_uses_its_own_key_and_url"],
}


def read_file(path: str, tree: str | None) -> str:
    if tree:
        result = subprocess.run(
            ["git", "show", f"{tree}:{path}"], cwd=ROOT, text=True, capture_output=True,
        )
        if result.returncode:
            return ""
        return result.stdout
    file = ROOT / path
    return file.read_text(encoding="utf-8") if file.is_file() else ""


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tree", help="inspect the result tree from git merge-tree")
    args = parser.parse_args()
    errors = []
    for path, markers in CHECKS.items():
        content = read_file(path, args.tree)
        for marker in markers:
            if marker not in content:
                errors.append(f"{path} 缺少自定义 Provider 扩展点 {marker!r}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print("自定义 Provider 的界面、钥匙串、后端和测试扩展点均存在。")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
