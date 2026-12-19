import hashlib
import importlib.util
import json
import os
from pathlib import Path
import unittest
import unittest.mock

spec = importlib.util.spec_from_file_location("update", Path(__file__).resolve().parents[1] / "scripts/update.py")
u = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u)


class SourceValidation(unittest.TestCase):
    def test_debian_selection_is_package_and_arch_specific(self):
        text = "\n\n".join(f"Package: {name}\nVersion: {version}\nArchitecture: {arch}" for name, version, arch in [
            ("chatgpt", "1.9.0", "amd64"), ("chatgpt", "1.10.0", "amd64"),
            ("other", "9.9.9", "amd64"), ("chatgpt", "8.0.0", "arm64")])
        self.assertEqual(u.select_package(text, "chatgpt", "amd64")["Version"], "1.10.0")
        self.assertEqual(u.select_package(text, "chatgpt", "amd64", "1.9.0")["Version"], "1.9.0")
        with self.assertRaises(ValueError):
            u.select_package(text, "chatgpt", "amd64", "7.0.0")

    def test_signed_index_hash_and_size_are_both_required(self):
        data = b"Package: chatgpt\n"
        digest = hashlib.sha256(data).hexdigest()
        self.assertEqual(u.checked_index(data, digest, len(data)), data.decode())
        for changed, size in [(data + b"evil", len(data)), (data, len(data) + 1)]:
            with self.assertRaises(ValueError):
                u.checked_index(changed, digest, size)

    def test_upstream_cannot_replace_pin_or_downgrade_silently(self):
        old = {"version": "1.2.3", "sources": {"x86_64-linux": {"url": "https://example.org/1.2.3", "hash": "old"}}}
        with self.assertRaises(ValueError):
            u.validate_transition(old, dict(old, version="1.2.2"))
        new = {"version": "1.2.3", "sources": {"x86_64-linux": {"url": "https://example.org/1.2.3", "hash": "changed"}}}
        with self.assertRaises(ValueError):
            u.validate_transition(old, new)
        u.validate_transition(old, old)

    def test_deb_path_cannot_escape_vendor_pool(self):
        for path in ["https://evil.test/chatgpt_1.2.3_amd64.deb", "pool/../chatgpt_1.2.3_amd64.deb",
                     "pool/main/chatgpt_1.2.3_amd64.deb?x", "pool/main/other.deb"]:
            with self.assertRaises(ValueError):
                u.deb_source(u.OPENAI_REPO, "chatgpt", {"Version": "1.2.3", "Filename": path, "SHA256": "a" * 64}, "amd64")

    def test_github_token_only_reaches_the_api_host(self):
        with unittest.mock.patch.dict(os.environ, {"GITHUB_TOKEN": "t"}):
            api = u.make_request("https://api.github.com/repos/o/r/releases/latest")
            self.assertEqual(api.unredirected_hdrs.get("Authorization"), "Bearer t")
            self.assertNotIn("Authorization", api.headers)
            for url in ["https://github.com/o/r/releases/download/v1/a", u.OPENAI_REPO, "https://api.github.com.evil.test/"]:
                req = u.make_request(url)
                self.assertFalse(req.has_header("Authorization"), url)
        with unittest.mock.patch.dict(os.environ, {}, clear=True):
            self.assertFalse(u.make_request("https://api.github.com/x").has_header("Authorization"))
        with self.assertRaises(ValueError):
            u.make_request("http://api.github.com/x")

    def test_every_recipe_is_updated_or_deliberately_not(self):
        # A new recipe must be wired into MANIFESTS, or listed in UNMANAGED with
        # a reason. Otherwise it stays out of the update, cooldown and
        # auto-merge machinery without anyone noticing: the workflows build
        # their matrices from --list, so this is the one place that can tell.
        self.assertEqual(set(u.pinned_packages()), set(u.PACKAGES))
        self.assertEqual(set(u.recipes()) - set(u.PACKAGES), set(u.UNMANAGED))
        self.assertTrue(all(u.UNMANAGED.values()), "an unmanaged package needs a reason")

    def test_every_pin_is_classified_by_how_it_is_verified(self):
        # scripts/automerge.sh reads this to decide whether a green build is
        # enough, and the Review workflow builds its list from it. A package
        # added without a trust level would otherwise be merged automatically
        # with nothing having looked at its artifact.
        self.assertEqual(set(u.TRUST) - {"inputs"}, set(u.PACKAGES))
        self.assertIn("inputs", u.TRUST, "the flake.lock bump needs a level too")
        self.assertTrue(set(u.TRUST.values()) <= set(u.TRUST_LEVELS))
        self.assertIn(u.REVIEWED_LEVEL, u.TRUST_LEVELS)
        # The level automerge.sh falls back to must be the one it gates on, so
        # an unclassified package fails closed.
        self.assertEqual(u.REVIEWED_LEVEL, "unsigned")
        # chatgpt-desktop is the only pin whose index signature is checked here.
        self.assertEqual([p for p, level in u.TRUST.items() if level == "signed"],
                         ["chatgpt-desktop"])

    def test_github_release_manifest_pins_the_named_assets_only(self):
        release = {
            "tag_name": "v2.0.0",
            "assets": [
                {"name": "lemonade-embeddable-2.0.0-ubuntu-x64.tar.gz",
                 "browser_download_url": "https://github.com/lemonade-sdk/lemonade/releases/download/v2.0.0/lemonade-embeddable-2.0.0-ubuntu-x64.tar.gz"},
                {"name": "lemonade-server_2.0.0-debian13_amd64.deb",
                 "browser_download_url": "https://github.com/lemonade-sdk/lemonade/releases/download/v2.0.0/lemonade-server_2.0.0-debian13_amd64.deb",
                 "digest": "sha256:" + hashlib.sha256(b"deb").hexdigest()},
                {"name": "lemonade-server_2.0.0-windows.exe",
                 "browser_download_url": "https://github.com/lemonade-sdk/lemonade/releases/download/v2.0.0/lemonade-server_2.0.0-windows.exe"},
            ],
        }
        payloads = {
            "https://api.github.com/repos/lemonade-sdk/lemonade/releases/latest": json.dumps(release).encode(),
            "https://github.com/lemonade-sdk/lemonade/releases/download/v2.0.0/lemonade-embeddable-2.0.0-ubuntu-x64.tar.gz": b"tar",
            "https://github.com/lemonade-sdk/lemonade/releases/download/v2.0.0/lemonade-server_2.0.0-debian13_amd64.deb": b"deb",
        }
        with unittest.mock.patch.object(u, "fetch", lambda url: payloads[url]):
            manifest = u.github_release_manifest("lemonade-server")
        self.assertEqual(manifest["version"], "2.0.0")
        # Both blocks pinned, the Windows asset ignored, and "sources" first.
        self.assertEqual(list(manifest), ["version", "sources", "resources"])
        self.assertEqual(manifest["sources"]["x86_64-linux"]["hash"], u.sri(hashlib.sha256(b"tar").hexdigest()))
        self.assertEqual(manifest["resources"]["x86_64-linux"]["url"],
                         release["assets"][1]["browser_download_url"])

    def test_github_release_manifest_refuses_a_bad_release(self):
        base = {"tag_name": "v2.0.0", "assets": [
            {"name": "fastflowlm_2.0.0_linux.tar.gz",
             "browser_download_url": "https://github.com/ROCm/FastFlowLM/releases/download/v2.0.0/fastflowlm_2.0.0_linux.tar.gz"}]}
        asset_url = base["assets"][0]["browser_download_url"]
        cases = [
            # A prerelease is never pinned automatically.
            dict(base, prerelease=True),
            # A renamed asset fails loudly instead of pinning another file.
            {"tag_name": "v2.0.0", "assets": [dict(base["assets"][0], name="fastflowlm_2.0.0_linux.tgz")]},
            # An asset served from somewhere other than this release.
            {"tag_name": "v2.0.0", "assets": [dict(base["assets"][0], browser_download_url="https://evil.test/x")]},
            # An upstream digest that disagrees with the bytes we hashed.
            {"tag_name": "v2.0.0", "assets": [dict(base["assets"][0], digest="sha256:" + "a" * 64)]},
            # A version shape the pin and the branch name cannot carry.
            {"tag_name": "v2.0", "assets": [{"name": "fastflowlm_2.0_linux.tar.gz",
                                             "browser_download_url": "https://github.com/ROCm/FastFlowLM/releases/download/v2.0/fastflowlm_2.0_linux.tar.gz"}]},
        ]
        for release in cases:
            payloads = {"https://api.github.com/repos/ROCm/FastFlowLM/releases/latest": json.dumps(release).encode(),
                        asset_url: b"tar",
                        "https://github.com/ROCm/FastFlowLM/releases/download/v2.0/fastflowlm_2.0_linux.tar.gz": b"tar"}
            with unittest.mock.patch.object(u, "fetch", lambda url: payloads[url]):
                with self.assertRaises(ValueError, msg=release):
                    u.github_release_manifest("fastflowlm")

    def test_a_reviewed_ceiling_holds_the_pin(self):
        # lemonade-server is pinned below the newest release on purpose
        # (PROVENANCE.md: glibc 2.43). The updater must stop at the ceiling
        # instead of proposing a release the recipe cannot run.
        ceiling = u.GITHUB_RELEASES["lemonade-server"]["max_version"]
        self.assertEqual(ceiling, "2026.44.1")

        def release(version):
            name = lambda template: template.format(version=version)
            return {"tag_name": f"v{version}", "assets": [
                {"name": name(template),
                 "browser_download_url": f"https://github.com/lemonade-sdk/lemonade/releases/download/v{version}/{name(template)}"}
                for template in u.GITHUB_RELEASES["lemonade-server"]["assets"].values()]}

        base = "https://api.github.com/repos/lemonade-sdk/lemonade/releases"
        payloads = {f"{base}/latest": json.dumps(release("2026.48.3")).encode(),
                    f"{base}/tags/v{ceiling}": json.dumps(release(ceiling)).encode(),
                    f"{base}/tags/v2026.48.3": json.dumps(release("2026.48.3")).encode()}
        fetch = lambda url: payloads.get(url, b"payload")
        with unittest.mock.patch.object(u, "fetch", fetch):
            held = u.github_release_manifest("lemonade-server")
            # An explicit version is still honoured, so --verify stays truthful.
            asked = u.github_release_manifest("lemonade-server", "2026.48.3")
        self.assertEqual(held["version"], ceiling)
        self.assertIn(ceiling, held["sources"]["x86_64-linux"]["url"])
        self.assertEqual(asked["version"], "2026.48.3")
        # The ceiling is the version already pinned, so the daily run re-hashes
        # it and validate_transition would catch a re-uploaded asset.
        self.assertEqual(held["version"],
                         json.loads((u.ROOT / "pkgs/lemonade-server/sources.json").read_text())["version"])

if __name__ == "__main__":
    unittest.main()
