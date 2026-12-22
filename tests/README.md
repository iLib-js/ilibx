# tests

Result-compatibility tests against iLib JS (not added yet, HLD BC02).

- The baseline is the iLib JS test expectations for features within the
  native API scope (HLD §7 #1).
- The flutter_ilib test expectations are a secondary check. Where they
  differ from iLib JS, iLib JS wins. The exception is where webOS custom
  data differs from the iLib JS data: those expectations exist only in
  flutter_ilib (webOS-specific expectations), so they are used there.
- Expected values are extracted into language-neutral data files, so the
  same cases can be shared across implementations. How they are brought
  into the repository is open (LLD §6 #16).
- Acceptance criterion: identical strings (no normalization), for both the
  open-source data and the webOS data.
