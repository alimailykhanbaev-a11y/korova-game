// Тихий режим для тестов: Godot не забирает фокус, окно невидимо, мышь не трогается.
// Подключается только через tools/quiet/godot-quiet; игру и Godot не меняет.
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>

static IMP swap(Class c, SEL s, id block) {
	Method m = class_getInstanceMethod(c, s);
	if (!m) return NULL;
	IMP old = method_getImplementation(m), imp = imp_implementationWithBlock(block);
	if (!class_addMethod(c, s, imp, method_getTypeEncoding(m))) method_setImplementation(m, imp);
	return old;
}
static void hide(NSWindow *w) {
	w.alphaValue = 0; w.ignoresMouseEvents = YES; w.hasShadow = NO;
	// во всех пространствах, в том числе поверх полноэкранного видео: окно прозрачное
	w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary |
		NSWindowCollectionBehaviorStationary | NSWindowCollectionBehaviorIgnoresCycle;
	[w orderFrontRegardless];
}
__attribute__((constructor)) static void start(void) {
	Class A = NSApplication.class, W = NSWindow.class;
	__block BOOL (*policy)(id, SEL, NSInteger);
	policy = (void *)swap(A, @selector(setActivationPolicy:), ^BOOL(id s, NSInteger p) {
		return policy(s, @selector(setActivationPolicy:), NSApplicationActivationPolicyAccessory);
	});
	swap(A, @selector(activateIgnoringOtherApps:), ^(id s, BOOL f) {});
	swap(A, @selector(activate), ^(id s) {});
	swap(A, @selector(requestUserAttention:), ^NSInteger(id s, NSInteger t) { return 0; });
	swap(NSRunningApplication.class, @selector(activateWithOptions:), ^BOOL(id s, NSUInteger o) { return NO; });
	swap(W, @selector(makeKeyAndOrderFront:), ^(NSWindow *w, id x) { hide(w); });
	swap(W, @selector(orderFront:), ^(NSWindow *w, id x) { hide(w); });
	swap(W, @selector(makeKeyWindow), ^(id w) {});
	swap(W, @selector(makeMainWindow), ^(id w) {});
	swap(W, @selector(toggleFullScreen:), ^(id w, id x) {});
	swap(W, @selector(occlusionState), ^NSUInteger(id w) { return NSWindowOcclusionStateVisible; });
	__block void (*alpha)(id, SEL, CGFloat);
	alpha = (void *)swap(W, @selector(setAlphaValue:), ^(id w, CGFloat a) { alpha(w, @selector(setAlphaValue:), 0); });
	__block void (*level)(id, SEL, NSInteger);
	level = (void *)swap(W, @selector(setLevel:), ^(id w, NSInteger l) { level(w, @selector(setLevel:), NSNormalWindowLevel); });
	[NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"tests"];
}

// Мышь и курсор принадлежат пользователю.
static CGError q_assoc(boolean_t c) { return kCGErrorSuccess; }
static CGError q_warp(CGPoint p) { return kCGErrorSuccess; }
static CGError q_hide(CGDirectDisplayID d) { return kCGErrorSuccess; }
#define INTERPOSE(n, o) __attribute__((used, section("__DATA,__interpose"))) static struct { const void *a, *b; } i_##o = { (void *)n, (void *)o };
INTERPOSE(q_assoc, CGAssociateMouseAndMouseCursorPosition)
INTERPOSE(q_warp, CGWarpMouseCursorPosition)
INTERPOSE(q_hide, CGDisplayHideCursor)
INTERPOSE(q_hide, CGDisplayShowCursor)
