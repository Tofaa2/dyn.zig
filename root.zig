const std = @import("std");

/// Generates a dynamic dispatch interface from a struct of function pointers.
pub fn Interface(comptime MethodSigs: type) type {
    return struct {
        ptr: *anyopaque,
        vtable: *const VTable,

        const Self = @This();
        pub const Method = std.meta.FieldEnum(MethodSigs);

        const ErasedFn = *const fn (ptr: *anyopaque, args_ptr: *const anyopaque, ret_ptr: *anyopaque) void;

        pub const VTable = vtable_type: {
            const info = @typeInfo(MethodSigs).@"struct";
            const n = info.fields.len;

            var field_names: [n][]const u8 = undefined;
            var field_types: [n]type = undefined;
            var field_attrs: [n]std.builtin.Type.StructField.Attributes = undefined;

            for (info.fields, 0..) |field, i| {
                field_names[i] = field.name;
                field_types[i] = ErasedFn;
                field_attrs[i] = .{
                    .@"align" = @alignOf(ErasedFn),
                    .@"comptime" = false,
                    .default_value_ptr = null,
                };
            }

            break :vtable_type @Struct(
                .auto,
                null,
                &field_names,
                &field_types,
                &field_attrs,
            );
        };

        pub fn init(pointer: anytype) Self {
            const PtrType = @TypeOf(pointer);
            const Impl = std.meta.Child(PtrType);

            const Gen = struct {
                const vtable: VTable = blk: {
                    var v: VTable = undefined;
                    const info = @typeInfo(MethodSigs).@"struct";

                    for (info.fields) |field| {
                        if (!@hasDecl(Impl, field.name)) {
                            @compileError("Missing implementation: " ++ @typeName(Impl) ++ "." ++ field.name);
                        }

                        const FnType = @typeInfo(field.type).pointer.child;
                        const fn_info = @typeInfo(FnType).@"fn";

                        const Wrapper = struct {
                            fn call_erased(p: *anyopaque, args_p: *const anyopaque, ret_p: *anyopaque) void {
                                const typed_ptr: PtrType = @ptrCast(@alignCast(p));

                                const ArgsTuple = std.meta.ArgsTuple(FnType);
                                const args: *const ArgsTuple = @ptrCast(@alignCast(args_p));

                                const RetType = fn_info.return_type.?;

                                if (RetType == void) {
                                    @call(.auto, @field(Impl, field.name), .{typed_ptr} ++ args.*);
                                } else {
                                    const ret: *RetType = @ptrCast(@alignCast(ret_p));
                                    ret.* = @call(.auto, @field(Impl, field.name), .{typed_ptr} ++ args.*);
                                }
                            }
                        };

                        @field(v, field.name) = Wrapper.call_erased;
                    }
                    break :blk v;
                };
            };

            return .{
                .ptr = @ptrCast(@constCast(pointer)),
                .vtable = &Gen.vtable,
            };
        }

        pub fn call(self: Self, comptime method: Method, args: anytype) ReturnType(method) {
            const method_name = @tagName(method);
            const func = @field(self.vtable, method_name);

            const ExpectedArgs = std.meta.ArgsTuple(GetFnType(method));
            const typed_args: ExpectedArgs = args;

            const RetType = ReturnType(method);

            if (RetType == void) {
                func(self.ptr, &typed_args, undefined);
            } else {
                var ret: RetType = undefined;
                func(self.ptr, &typed_args, &ret);
                return ret;
            }
        }

        fn GetFnType(comptime method: Method) type {
            // .Struct -> .@"struct"
            const info = @typeInfo(MethodSigs).@"struct";
            inline for (info.fields) |field| {
                if (std.mem.eql(u8, field.name, @tagName(method))) {
                    // .Pointer -> .pointer
                    return @typeInfo(field.type).pointer.child;
                }
            }
            unreachable;
        }

        fn ReturnType(comptime method: Method) type {
            // .Fn -> .@"fn"
            return @typeInfo(GetFnType(method)).@"fn".return_type.?;
        }
    };
}
