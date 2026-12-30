# Setup

Once, with the `gh` command logged in.

1. Turn on Pages, published by GitHub Actions, and let `main` deploy:

       R=denisl78/linux-repo
       gh api -X POST repos/$R/pages -f build_type=workflow
       gh api -X PUT repos/$R/environments/github-pages --input - <<< \
         '{"deployment_branch_policy": {"protected_branches": false, "custom_branch_policies": true}}'
       gh api -X POST repos/$R/environments/github-pages/deployment-branch-policies -f name=main -f type=branch

   If the last one says that it already exists, that is fine.

2. Make the signing key, and store it where only the jobs of that environment can read it:

       export GNUPGHOME=$(mktemp -d)
       gpg --batch --passphrase '' --quick-generate-key 'linux-repo packages' rsa4096 sign never
       (umask 077; gpg --armor --export-secret-keys > ~/linux-repo-signing-key.asc)
       gh secret set PACKAGE_SIGNING_KEY --env github-pages -R $R < ~/linux-repo-signing-key.asc
       rm -rf "$GNUPGHOME"; unset GNUPGHOME

   Move `~/linux-repo-signing-key.asc` to a password manager and delete the file. Whoever has it can sign packages that
   your users' computers trust. If it is lost, every user has to trust a new key. When pr2bar moves here, its users trust
   this key instead of pr2bar's.

3. Publish the first time:

       gh workflow run publish.yml -R $R
