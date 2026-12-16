# Included by PhantomIdeLayout.cmake in every directory that calls project().
get_property(_phantom_ide_group_files GLOBAL PROPERTY PHANTOM_IDE_FILES)
source_group(TREE "${CMAKE_SOURCE_DIR}" FILES ${_phantom_ide_group_files})
unset(_phantom_ide_group_files)
