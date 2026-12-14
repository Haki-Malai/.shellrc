#import <Foundation/Foundation.h>

// Keep a dedicated app identity for the removable-volume prompt. Run only the
// installed checkout's check, never a command supplied by the caller.
int main(void) {
    @autoreleasepool {
        NSString *script = [NSBundle.mainBundle objectForInfoDictionaryKey:@"ShellrcScript"];
        if (!script.isAbsolutePath) return 1;

        NSTask *task = [[NSTask alloc] init];
        task.executableURL = [NSURL fileURLWithPath:@"/bin/bash"];
        task.arguments = @[script, @"check"];
        NSError *error = nil;
        if (![task launchAndReturnError:&error]) {
            NSLog(@"Colima Autoheal: %@", error);
            return 1;
        }
        [task waitUntilExit];
        return task.terminationStatus;
    }
}
