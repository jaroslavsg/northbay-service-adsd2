/**
 * Checks the Knowledge permission sets (NB2-15): what each one grants, and what a user with only
 * that permission set can and cannot do with Knowledge articles.
 */
@IsTest
private class KnowledgePermissionSetsTest {

    private static final String READER = 'Knowledge_Reader';
    private static final String AUTHOR = 'Knowledge_Author';
    private static final String PUBLISHER = 'Knowledge_Publisher';

    // --- What the permission sets grant ---------------------------------------

    @IsTest
    static void shouldOnlyLetReaderReadArticles() {
        PermissionSet reader = permissionSet(READER);
        ObjectPermissions access = articleAccess(reader.Id);

        Assert.isTrue(access.PermissionsRead, 'Reader should read articles');
        Assert.isFalse(access.PermissionsCreate, 'Reader should not create articles');
        Assert.isFalse(access.PermissionsEdit, 'Reader should not edit articles');
        Assert.isFalse(access.PermissionsDelete, 'Reader should not delete articles');
        Assert.isTrue(reader.PermissionsAllowViewKnowledge, 'Reader should be allowed to view Knowledge');
        Assert.isFalse(reader.PermissionsEditKnowledge, 'Reader should not have Manage Articles');
        Assert.isFalse(reader.PermissionsPublishArticles, 'Reader should not publish');
        Assert.isFalse(reader.PermissionsViewDraftArticles, 'Reader should not see drafts');
    }

    @IsTest
    static void shouldLetAuthorCreateDraftsButNotPublish() {
        PermissionSet author = permissionSet(AUTHOR);
        ObjectPermissions access = articleAccess(author.Id);

        Assert.isTrue(access.PermissionsCreate, 'Author should create articles');
        Assert.isTrue(access.PermissionsEdit, 'Author should edit articles');
        Assert.isFalse(access.PermissionsDelete, 'Author should not delete articles');
        Assert.isTrue(author.PermissionsEditKnowledge, 'Author should have Manage Articles');
        Assert.isTrue(author.PermissionsViewDraftArticles, 'Author should see drafts');
        Assert.isFalse(author.PermissionsPublishArticles, 'Author should not publish');
        Assert.isFalse(author.PermissionsArchiveArticles, 'Author should not archive');
    }

    @IsTest
    static void shouldCarryCreateDraftsPermissionOnlyOnAuthor() {
        Assert.isTrue(hasCustomPermission(permissionSet(AUTHOR).Id, 'Create_Knowledge_Drafts'),
            'Author should have the Create Knowledge Drafts custom permission');
        Assert.isFalse(hasCustomPermission(permissionSet(READER).Id, 'Create_Knowledge_Drafts'),
            'Reader should not have the Create Knowledge Drafts custom permission');
        Assert.isFalse(hasCustomPermission(permissionSet(PUBLISHER).Id, 'Create_Knowledge_Drafts'),
            'Publisher should not have the Create Knowledge Drafts custom permission');
    }

    @IsTest
    static void shouldLetOnlyPublisherPublishAndArchive() {
        PermissionSet publisher = permissionSet(PUBLISHER);

        // Salesforce needs Create and Delete on the article object to publish, because publishing replaces the draft version.
        Assert.isTrue(articleAccess(publisher.Id).PermissionsDelete, 'Publisher needs Delete on articles to publish');
        Assert.isTrue(articleAccess(publisher.Id).PermissionsCreate, 'Publisher needs Create on articles to publish');
        Assert.isTrue(publisher.PermissionsPublishArticles, 'Publisher should publish');
        Assert.isTrue(publisher.PermissionsArchiveArticles, 'Publisher should archive');
        Assert.isTrue(publisher.PermissionsViewDraftArticles, 'Publisher should see drafts');
        Assert.isTrue(publisher.PermissionsEditKnowledge, 'Publisher needs Manage Articles to see drafts of other authors');
        Assert.isFalse(permissionSet(READER).PermissionsPublishArticles, 'Reader should not publish');
        Assert.isFalse(permissionSet(AUTHOR).PermissionsPublishArticles, 'Author should not publish');
    }

    // --- What users with only that permission set can do ----------------------

    @IsTest
    static void shouldLetAuthorSaveDraftArticle() {
        User author = createUser('author', new List<String>{ AUTHOR });

        Test.startTest();
        System.runAs(author) {
            insert newArticle('author-draft');
        }
        Test.stopTest();

        List<Knowledge__kav> saved = [
            SELECT Id, PublishStatus, Answer__c FROM Knowledge__kav
            WHERE PublishStatus = 'Draft' AND UrlName = 'author-draft'
        ];
        Assert.areEqual(1, saved.size(), 'The author should have saved one draft article');
        Assert.areEqual('<p>Answer text</p>', saved[0].Answer__c, 'The answer should be saved on the article');
    }

    @IsTest
    static void shouldNotLetReaderCreateArticle() {
        User reader = createUser('reader', new List<String>{ READER });

        Test.startTest();
        Boolean denied = false;
        System.runAs(reader) {
            try {
                insert newArticle('reader-draft');
            } catch (Exception e) {
                // Salesforce reports a missing create permission on Knowledge__kav as a TypeException.
                Assert.isTrue(e.getMessage().containsIgnoreCase('not allowed'),
                    'Unexpected error when a reader creates an article: ' + e.getMessage());
                denied = true;
            }
        }
        Test.stopTest();

        Assert.isTrue(denied, 'A reader should not be able to create an article');
        Assert.areEqual(0, [SELECT COUNT() FROM Knowledge__kav WHERE PublishStatus = 'Draft' AND UrlName = 'reader-draft'],
            'No article should have been saved');
    }

    @IsTest
    static void shouldNotLetAuthorPublishButLetPublisherPublish() {
        User author = createUser('author', new List<String>{ AUTHOR });
        User publisher = createUser('publisher', new List<String>{ PUBLISHER });
        Knowledge__kav article = newArticle('to-publish');
        System.runAs(author) {
            insert article;
        }
        Id articleId = [SELECT KnowledgeArticleId FROM Knowledge__kav WHERE Id = :article.Id].KnowledgeArticleId;

        Test.startTest();
        Boolean authorDenied = false;
        System.runAs(author) {
            try {
                KbManagement.PublishingService.publishArticle(articleId, true);
            } catch (Exception e) {
                authorDenied = true;
            }
        }
        Assert.isTrue(authorDenied, 'An author should not be able to publish');
        Assert.areEqual(0, [SELECT COUNT() FROM Knowledge__kav WHERE PublishStatus = 'Online' AND KnowledgeArticleId = :articleId],
            'The article should still not be online');

        System.runAs(publisher) {
            KbManagement.PublishingService.publishArticle(articleId, true);
        }
        Test.stopTest();

        Assert.areEqual(1, [SELECT COUNT() FROM Knowledge__kav WHERE PublishStatus = 'Online' AND KnowledgeArticleId = :articleId],
            'The publisher should have published the article');
    }

    // --- Helpers --------------------------------------------------------------

    private static PermissionSet permissionSet(String name) {
        return [
            SELECT Id, PermissionsAllowViewKnowledge, PermissionsEditKnowledge, PermissionsPublishArticles,
                PermissionsArchiveArticles, PermissionsViewDraftArticles
            FROM PermissionSet WHERE Name = :name
        ];
    }

    private static ObjectPermissions articleAccess(Id permissionSetId) {
        return [
            SELECT PermissionsRead, PermissionsCreate, PermissionsEdit, PermissionsDelete
            FROM ObjectPermissions WHERE ParentId = :permissionSetId AND SobjectType = 'Knowledge__kav'
        ];
    }

    private static Boolean hasCustomPermission(Id permissionSetId, String developerName) {
        return [
            SELECT COUNT() FROM SetupEntityAccess
            WHERE ParentId = :permissionSetId AND SetupEntityType = 'CustomPermission'
                AND SetupEntityId IN (SELECT Id FROM CustomPermission WHERE DeveloperName = :developerName)
        ] > 0;
    }

    private static Knowledge__kav newArticle(String urlName) {
        return new Knowledge__kav(
            Title = 'Test article ' + urlName,
            UrlName = urlName,
            Summary = 'Summary for ' + urlName,
            Answer__c = '<p>Answer text</p>',
            Language = 'en_US'
        );
    }

    /**
     * Creates a Standard User with the Knowledge User licence and only the given permission sets.
     * @param alias Short name used in the alias, last name and username
     * @param permissionSetNames API names of the permission sets to assign
     * @return The inserted user
     */
    private static User createUser(String alias, List<String> permissionSetNames) {
        String unique = String.valueOf(System.currentTimeMillis()) + alias;
        User user = new User(
            Username = unique + '@northbay.example.com.test',
            Alias = alias.left(8),
            LastName = 'Knowledge ' + alias,
            Email = 'noreply@northbay.example.com',
            ProfileId = [SELECT Id FROM Profile WHERE Name = 'Standard User'].Id,
            TimeZoneSidKey = 'Europe/Riga',
            LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8',
            LanguageLocaleKey = 'en_US',
            UserPermissionsKnowledgeUser = true
        );
        // Setup objects (users, permission set assignments) are created in their own context to avoid mixed DML.
        System.runAs(new User(Id = UserInfo.getUserId())) {
            insert user;
            List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
            for (PermissionSet ps : [SELECT Id FROM PermissionSet WHERE Name IN :permissionSetNames]) {
                assignments.add(new PermissionSetAssignment(AssigneeId = user.Id, PermissionSetId = ps.Id));
            }
            insert assignments;
        }
        return user;
    }
}
