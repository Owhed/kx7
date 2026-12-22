#import <Foundation/Foundation.h>

@class KXTLObject;

extern NSString *const KXStoriesChangedNotification;

// Active stories of contacts and channels (stories.getAllStories), kept in memory and updated by updateStory /
// updateReadStories. Each entry is a peerStories object; unread first, then by the newest story.
@interface KXStories : NSObject

+ (instancetype)shared;

@property (nonatomic, strong, readonly) NSArray *peerStories;

- (void)reload;
- (void)clear;
- (void)applyUpdate:(KXTLObject *)update;                  // updateStory, updateReadStories
- (void)putUsers:(NSArray *)users chats:(NSArray *)chats;

- (NSArray *)storiesForPeer:(NSString *)peer;              // storyItem objects, oldest first
- (bool)peerHasUnread:(NSString *)peer;
- (int32_t)maxReadIdForPeer:(NSString *)peer;
- (void)markReadPeer:(NSString *)peer maxId:(int32_t)maxId;
- (void)loadStoriesForPeer:(NSString *)peer completion:(void (^)(NSArray *stories))completion; // fills skipped items

@end
