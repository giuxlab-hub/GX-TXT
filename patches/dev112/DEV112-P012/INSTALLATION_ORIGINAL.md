# Reversible P012 source update and recovery

Use the complete matching `patch/atomic` directory. The standalone installer imports no framework and changes source only. It does not launch GX-TXT, choose an active release, change services or modify preferences. Installation and activation require separate authorization.

The target must be a stopped installation copy matching every baseline source byte, size and mode. Keep it stopped and prevent concurrent launch throughout apply, rollback and recovery. `--stopped-target` acknowledges that operational boundary; process scanning is not a universal launch lock.

```sh
cd /absolute/path/to/package/patch/atomic
python3 apply.py check /absolute/path/to/disposable-framework
python3 apply.py apply /absolute/path/to/disposable-framework --stopped-target
python3 apply.py status /absolute/path/to/disposable-framework
python3 apply.py rollback /absolute/path/to/disposable-framework --stopped-target
```

Apply uses Linux `renameat2(RENAME_EXCHANGE)` on one filesystem. Exact source drift, introduced-path collisions, links, special files, ownership conflicts, mount aliases and unsupported managed-source attributes are refused. Preserve the original installer ownership/group boundary and all metadata limits. Wholly unmanaged directory subtrees move intact, preserving their original identities; Session roots mixed with release-owned source are outside that guarantee. New unmanaged data survives rollback. No original scientific data file is rewritten or chmodded by the installer.

The sibling `.TARGET_NAME.gxtxt-source-transactions` directory contains protected journals, intents, lock and receipts. Keep it with the target. Both the accepted P011-bis baseline and this successor retain the generic early startup guard. Pending transactions must be recovered with the exact package that began them; never remove a marker, journal or retired tree manually.

```sh
python3 apply.py recover /absolute/path/to/disposable-framework --stopped-target
```

The source cutover is atomic; subsequent unmanaged-directory identity recovery is journaled. Success requires full source/mode and unmanaged-identity readback. A repeated successful operation with its matching receipt is an unchanged no-op. Independent qualification must record actual normal apply/rollback and bounded interruption recovery for this exact packet in a separate acceptance receipt. An absent or failing receipt means package qualification is incomplete. That receipt grants no installation or activation authority elsewhere.
