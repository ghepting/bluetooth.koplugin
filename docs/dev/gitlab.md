# With GitHub down

The copy on GitLab.com (a mirror of this repository on GitHub) has `.gitlab-ci.yml`: the same checks, and a release started by hand. They run only while GitLab is the active forge (ninja-fleet's `just deploy-forge bluetooth.koplugin gitlab`), so the mirror's pushes and tags start nothing there. The update check reads GitHub's releases, so a GitLab release is only for installing the zip by hand.

To release on GitLab:

1. Merge the commit release-please would have made, `chore(main): release X.Y.Z`: the version in `.release-please-manifest.json` and `_meta.lua`, and its notes in `CHANGELOG.md`. Its release branch, `release-please--branches--main`, is mirrored too, and will do if main hasn't moved since.
2. Tag that commit `vX.Y.Z` and push the tag to GitLab only: `git push git@gitlab.com:ghepting/bluetooth.koplugin.git vX.Y.Z`. Never to `upstream`.
3. In the tag's pipeline, once `check` passes, start `release`. It refuses a tag that doesn't match both version files, builds the zip as `release.yml` does, and publishes the release with the zip. `CI_COMMIT_TAG=vX.Y.Z DRY_RUN=1 tools/gitlab-release.sh` builds it locally without publishing.

Once GitHub is back:

1. In ninja-fleet, `just failback bluetooth.koplugin` pushes main and the tag to GitHub and makes GitHub the active forge.
2. Publish the same zip on GitHub: `glab release download vX.Y.Z -R ghepting/bluetooth.koplugin`, then `gh release create vX.Y.Z bluetooth.koplugin.zip --verify-tag --title vX.Y.Z --notes "..."` with the CHANGELOG section. Release-please finds the tag and carries on from it.
3. Close release-please's old release pull request for X.Y.Z if it is still open.
