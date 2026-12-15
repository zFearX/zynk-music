# error_prone_annotations includes javac-only annotation metadata. Android has
# no javax.lang.model API; this compiler enum is never executed by our tests.
-dontwarn javax.lang.model.element.Modifier
