# P012 scientific ownership

| Operation | Authoritative state and behavior |
| --- | --- |
| Dataset and Variable editing | The Session Registry and Dataset revision identify the scientific source. The Variables editor submits changed fields, detects peer edits, and uses committed metadata for Preview. |
| Dataset navigation | The Catalog worker provides a derived navigation index. While a writer holds the Registry, the busy SourceWatch check invalidates its cached observation. A subsequent scientific edit still triggers revalidation. |
| Curve Viewer | PlotSpec and the Unit Registry determine the physical viewport. Graph publication preserves the chosen presentation and source binding. A stored Graph opened in a fresh process displayed `time_s (h)` over the equivalent physical range. |
| Curve Fitter | The Fitter owns loaded sources, pending chooser edits and accepted-fit History. Removing its last loaded source clears the filter attached to that source. |
| Scientific Worksheet | The Worksheet owns formulas and the selected rectangle. The public Dataset writer publishes the table with its Variable schema. Numeric and Signal operations keep their provider argument and result contracts. |
| Mathematics Explorer | The mathematical provider qualifies evaluations and derivatives against the stored Function family, coordinate units and domain. Existing Workspace, Dataset and Graph owners retain their identities and provenance. |
| Scientific Libraries and 3D CAD | The Library retains original scientific bytes through managed Resources. The Workbench retains geometry through its canonical document and existing geometry services. |

Read the public contracts and each module manual for supported scientific families, units and publication options. The independent acceptance records specify the scientific inputs, exact source revision, scientific result, native GUI actions and remaining limitations for each qualified change. [Public contracts](API_CONTRACTS.md)
