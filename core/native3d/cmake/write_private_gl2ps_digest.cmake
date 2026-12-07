# Bind the compiled engine to the exact privately built rendering dependency.
if(NOT DEFINED INPUT OR NOT DEFINED OUTPUT OR NOT EXISTS "${INPUT}")
  message(FATAL_ERROR "Private GL2PS digest requires the completed owned library")
endif()
file(SHA256 "${INPUT}" dependency_sha256)
get_filename_component(output_directory "${OUTPUT}" DIRECTORY)
file(MAKE_DIRECTORY "${output_directory}")
file(WRITE "${OUTPUT}" "#define GX3DE_PRIVATE_GL2PS_SHA256 \"${dependency_sha256}\"\n")
