# Cable Supports

Cable Supports ships with GX-TXT as an offline mechanical component library. Open it from Configuration → Libraries → Mechanical Components or from Scientific Libraries. Right-click a record to open an editable draft in Mechanical Component Editor or import it into the active session. Use the same Configuration page to import, update or remove other libraries of mechanical parts.

The included designs cover grommets, glands, bushings, feed-throughs, clips, clamps, saddles, brackets, cable ties, tie anchors, sleeves and edge protectors. The solids, mounting points and nominal clearances are design-reference geometry. Component-specific performance ratings and quantitative material properties require documentation or measurement.

The standard GX-TXT Library ZIP contains `library.ini`, `payload/library.gxsrl` and `SHA256SUMS.txt`. Its type is `mechanical.components`, provider `library.mechanical.components`, format version 1. The source `build_catalog.py` reproduces the included archive and exposes a builder accepting validated Mechanical Component definitions, an archive path, library version, library ID and name. To update a collection, keep its library ID, increment its version and select the installed collection before choosing Update.
