# Learning DNA mapping review

The workbook uses activity names. Catalog IDs were matched using workbook chapter and activity numbers, registered Dart widgets, and uniquely matching titles. Some concept links still need educational review. Activities without an ID below require reconciliation before they can be opened reliably.

The Class 10 bundled catalog identifies Decimal Sorter as 2261 while the current local widget registry uses 833. Learning DNA recognizes both identifiers.

## How to resolve the remaining activities

1. Export or inspect the activity catalog returned for each class and curriculum. Record each activity's class, chapter, display name, activity ID and local mapping ID.
2. Match each workbook row to the corresponding catalog activity by checking its lesson content and curriculum. Do not assume the chapter number alone identifies a Class 8 curriculum.
3. Add the confirmed catalog mapping ID to the matching row in `assets/learning_dna/activity_mapping.json`. Add that same ID to each matching recommendation entry. Do not assign the same ID to unrelated workbook activities.
4. Ensure the ID is present in the correct local registry and the class is prepared for offline practice. Online practice looks for the same ID in the student’s available server catalog.
5. Have a maths teacher review the prerequisite relationships and run the focused tests below.

`flutter test --no-pub test/learning_dna_database_test.dart`

`flutter analyze`

If a zero-score quiz is missing, inspect the student's `/zsl/get-subject-performance` response. A per-activity `attempted_quiz` flag is needed to distinguish zero correct answers from an unattempted quiz. Confirm the response and score semantics with the backend team before requesting changes. Remove tokens and personal information before sharing a response sample.

| Class | Chapter | Workbook activity |
| --- | --- | --- |
| 10 | Triangles | Pythagoras Puzzle |
| 10 | Triangles | Similarity Lab |
| 10 | Triangles | BPT Explorer |
| 10 | Triangles | The Similarity Lab |
| 10 | Introduction to Trigonometry | Trigonometry: Missing Ratios Solver |
| 10 | Introduction to Trigonometry | Trigonometric Expression Solver |
| 10 | Introduction to Trigonometry | Trigonometric Ratios: Substitution Discovery |
| 9 | Introduction to Linear Polynomials | Remainder Theorem |
| 8 | Exploring Some Geometric Themes | 2D Representation (Isometric vs. Oblique Sketches) |
| 8 | Mensuration (old NCERT content) | Area of Trapezium |
| 8 | Mensuration (old NCERT content) | Area of General Quadrilaterals & Polygons |
| 8 | Mensuration (old NCERT content) | Surface Area of Cuboid & Cube |
| 8 | Mensuration (old NCERT content) | Surface Area of Cylinder |
| 8 | Mensuration (old NCERT content) | Volume of Solids |
| 8 | Data Handling (old NCERT content) | Organizing Data |
| 8 | Data Handling (old NCERT content) | Histograms |
| 8 | Data Handling (old NCERT content) | Pie Charts |
| 8 | Data Handling (old NCERT content) | Chance & Probability |
| 8 | Data Handling (old NCERT content) | Real-Life Probability |
| 8 | Introduction to Graphs (old NCERT content) | Line Graphs (Time-Series Data) |
| 8 | Introduction to Graphs (old NCERT content) | Coordinate System |
| 8 | Introduction to Graphs (old NCERT content) | Linear Graphs |
| 8 | Introduction to Graphs (old NCERT content) | Applications of Linear Graphs |
| 7 | Number Play | The Taller-Than-Me Lineup |
