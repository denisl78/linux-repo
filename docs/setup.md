# Setup

Once, with the `gh` command logged in.

1. Turn on Pages, published by GitHub Actions, and let `main` deploy:

       R=denisl78/linux-repo
       gh api -X POST repos/$R/pages -f build_type=workflow
       gh api -X PUT repos/$R/environments/github-pages --input - <<< \
         '{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}'
       gh api -X POST repos/$R/environments/github-pages/deployment-branch-policies -f name=main -f type=branch

   If the last one says that it already exists, that is fine.

2. The signing key, where only the jobs of that environment can read it. pr2bar's key, so that pr2bar can publish here
   later without its users trusting a new key:

       gh secret set PACKAGE_SIGNING_KEY --env github-pages -R $R < pr2bar-signing-key.asc

   Delete the file afterwards. For a key of its own instead, make one as pr2bar's `docs/package-repository.md` shows.

3. Publish the first time:

       gh workflow run publish.yml -R $R
