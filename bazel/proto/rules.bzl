"""
Rules for generating Go source files from proto files.

based on https://github.com/bazelbuild/rules_go/issues/2111#issuecomment-1355927231
"""

load("@aspect_bazel_lib//lib:write_source_files.bzl", "write_source_files")
load("@io_bazel_rules_go//go:def.bzl", "GoLibrary", "go_context")
load("@io_bazel_rules_go//proto:compiler.bzl", "GoProtoCompiler")

def _output_go_library_srcs_impl(ctx):
    go = go_context(ctx)

    srcs_of_library = []
    importpath = ""
    for src in ctx.attr.deps:
        lib = src[GoLibrary]
        go_src = go.library_to_source(go, ctx.attr, lib, False)
        if importpath and lib.importpath != importpath:
            fail(
                "importpath of all deps must match, got {} and {}",
                importpath,
                lib.importpath,
            )
        importpath = lib.importpath
        srcs_of_library.extend(go_src.srcs)

    if len(srcs_of_library) != 2:
        fail("expected at least one src for library, got {}", len(srcs_of_library))

    if not ctx.attr.out_pb_go:
        fail("must specify out_pb_go for now")
    if not ctx.attr.out_grpc_pb_go:
        fail("must specify out_grpc_pb_go for now")

    pb_go = None
    grpc_go = None

    for src in srcs_of_library:
        if src.path.endswith("_grpc.pb.go"):
            grpc_go = src
        elif not src.path.endswith("_grpc.pb.go") and src.path.endswith(".pb.go"):
            pb_go = src
        else:
            fail("expected src to end with .pb.go or _grpc.pb.go, got {}", src)
    if not pb_go:
        fail("expected a src to end with .pb.go, got {}", srcs_of_library)
    if not grpc_go:
        fail("expected a src to end with _grpc.pb.go, got {}", srcs_of_library)

    ctx.actions.run_shell(
        inputs = [pb_go],
        outputs = [ctx.outputs.out_pb_go],
        progress_message = "Copying {} to {}".format(pb_go, ctx.outputs.out_pb_go),
        arguments = [pb_go.path, ctx.outputs.out_pb_go.path],
        command = """cp "$1" "$2" """,
    )
    ctx.actions.run_shell(
        inputs = [grpc_go],
        outputs = [ctx.outputs.out_grpc_pb_go],
        progress_message = "Copying {} to {}".format(grpc_go, ctx.outputs.out_grpc_pb_go),
        arguments = [grpc_go.path, ctx.outputs.out_grpc_pb_go.path],
        command = """cp "$1" "$2" """,
    )

output_go_library_srcs = rule(
    implementation = _output_go_library_srcs_impl,
    attrs = {
        "compiler": attr.label(
            providers = [GoProtoCompiler],
            default = "@io_bazel_rules_go//proto:go_proto",
        ),
        "deps": attr.label_list(
            providers = [GoLibrary],
            aspects = [],
        ),
        "out_grpc_pb_go": attr.output(
            doc = ("Name of output _grpc.pb.go file. If not specified, the file name " +
                   "of the generated source file will be used."),
            mandatory = False,
        ),
        "out_pb_go": attr.output(
            doc = ("Name of output .pb.go file. If not specified, the file name " +
                   "of the generated source file will be used."),
            mandatory = False,
        ),
        "_go_context_data": attr.label(
            default = "@io_bazel_rules_go//:go_context_data",
        ),
    },
    toolchains = ["@io_bazel_rules_go//go:toolchain"],
)

def write_go_proto_srcs(name, go_grpc_library, src_pb_go, src_grpc_pb_go, visibility = None):
    out_pb_go = "__generated_" + src_pb_go
    out_grpc_pb_go = "__generated_" + src_grpc_pb_go
    output_go_library_srcs(
        name = name + "_generated",
        deps = [go_grpc_library],
        out_pb_go = out_pb_go,
        out_grpc_pb_go = out_grpc_pb_go,
        visibility = ["//visibility:private"],
    )

    write_source_files(
        name = name,
        files = {
            src_pb_go: out_pb_go,
            src_grpc_pb_go: out_grpc_pb_go,
        },
        diff_test = False,
        visibility = visibility,
    )
