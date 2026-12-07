<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Giux Lab Inventory source

Use **Scientific Libraries → Catalog** to browse the Inventory. Select `giux-inventory` and choose **Load catalog**. Select a category or one of its families, optionally enter a search term, and use **Previous** and **Next** to page the results. **Preview and import** opens the selected record in the existing Sources review pane. Return to Catalog to continue from the same page.

Open **Scientific Libraries → Sources** and select `giux-inventory`. If the source has not been registered in this profile, choose **Register installed connector**, then select `source.giux_inventory` and enter a Library ID such as `giux-inventory`.

Choose **Warehouse token** in Catalog, paste the token issued by Giux Lab Inventory, and choose **Save token**. GX-TXT reads the saved token when it makes a request, including after a restart. To renew it, save the replacement token in the same window and reload the catalog.

The token is plain text in the local `giux-inventory/token` file under the GX-TXT credential home, or under the GX-TXT configuration directory when a credential home is not configured. On Linux the file is private to the workstation account. GX-TXT sends the token in the `X-LLM-Token` header over HTTPS to `magazzino.giux-lab.it`. The Warehouse server determines token expiration.

## Search and import

- Enter a term such as `LM358`. Exact selectors include `code:C5213`, `mpn:LM358P`, `manufacturer:Texas Instruments`, `category:operational-amplifiers`, and `family:texas-instruments-lm358-dual-operational-amplifiers`. Category and family selectors also accept numeric API IDs.
- Append `page:2` to repeat a broader query at the next page. Search previews show inventory identity, category and quantity when the server provides them.
- Preview one exact result and select its component row. Leave **Download selected linked files** checked to keep locally available media and model bytes. Enter a destination prefix and choose **Import selected into persistent Libraries**. For example, prefix `inventory` produces `inventory-electronics.components`.
- The saved component is available through the normal Library record, Component Editor, and Import to Session operations. Files saved locally can be used without a Warehouse connection.

The importer preserves the parsed source detail, typed technical fields, stock and supplier information, source revision, model pin order, and model provenance. Component and family SPICE models are represented separately in the component's model table. The original model text is attached when the API exposes it. Unsupported or unavailable attachments retain their metadata and diagnostic. Up to 24 MiB of file data are downloaded per component. Reimport of the same stable component identity keeps locally edited fields and usable files.

Only the Warehouse read API is used. Importing writes to the selected local Scientific Library.
