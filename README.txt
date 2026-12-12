A-Project Admin publish pack

1) Unzip so publish.cmd sits next to pack/ and tools/.
2) Run publish.cmd — hashes, drops stale manifests, signs, makes a local commit.
   Stale manifests/*.json and their .sig are removed and committed. news/ stays.
3) Push yourself:
     cd _repos\distribution
     git push origin HEAD

No Rust. No auto-push.
Needs: git, signing key in %USERPROFILE%\.aproject\
Optional: gh only for local Release uploads.
