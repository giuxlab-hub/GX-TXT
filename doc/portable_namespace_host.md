# Portable Namespace host contract

Namespace ZIP review, import and export are user/admin Session operations. The
host entry points are `portableNamespaceImportReview`, `portableNamespaceImport`,
`portableNamespaceExportReview` and `portableResourceExportNamespaces`.
They do not register a Script Bridge import, destination-path write capability,
or permission to clear a Module's private Dataset context. Existing portable
Group export and read-only inspection bindings keep their original authority.

Import requires a fresh reviewed archive, current Session identity, current
Namespace declarations and sharing rules, and an explicit decision for every
Dataset collision. A changed review is refused. Dataset and Group owners retain
canonical payload checks, identity remapping, membership history, reference
review, replacement recovery archives and their original write guards.

The Dataset transaction owns imported files, Namespace Manifest fields and the
import receipt together. Unrelated freshly committed Manifest fields and opaque
extensions are preserved. Namespace import does not commit pending removal of a
saved declaration. Ordinary Manifest writers share the physical Session lease
across operational profiles; contention refuses and can be retried. An interrupted
Project participant requires its original operational profile's recovery before
Dataset access resumes. A missing or replaced participant volume is refused.

After Dataset COMMIT, a cleanup failure is a committed result with a separate
diagnostic, not a rollback. Temporary allocation release, Project journal cleanup
and presentation refresh do not create a second scientific write authority.
