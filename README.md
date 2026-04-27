# dyn.zig
A dynamic dispatch library in pure zig


Example usage:
```zig

const Interface = @import("dyn.zig").Interface;

pub const AnimalTemplate = struct {

    // Fill with your own functions later
    noise: *const fn() void,
};

pub const Animal = Interface(PluginTemplate)


pub fn main() !void {

    const Dog = struct {
        pub fn noise(self: *@This()) void {
            std.debug.print("Woof!\n", .{});
        }
    }

    const animal = Animal.init(&Dog{});

    animal.call(.noise, .{}); // Methods supplied in template can be accessed via type safe enum

}
    
```
