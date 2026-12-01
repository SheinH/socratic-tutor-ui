# Day 1

## Simple And Prepared Statements

**Learning Objectives**

After completing this module, associates should be able to:

- Define what a `Statement` and `PreparedStatement` are in JDBC
- Understand the implementation of each interface
- Differentiate between the two statements

**Description**

In Java, `Statement` and `PreparedStatement` are two types of objects used for executing SQL queries and statements against a database. They are part of the JDBC (Java Database Connectivity) API, which provides a standard way to interact with databases using Java.

A `Statement` object allows you to execute SQL queries directly, while a `PreparedStatement` object provides a pre-compiled SQL statement that can be executed multiple times with different parameter values. Both `Statement` and `PreparedStatement` can be used for executing SQL queries and updates, but `PreparedStatement` offers several advantages in terms of performance and security.

Once we have the `Connection` object, we can write our SQL and execute it:

```
Statement stmt = conn.createStatement();
String sql = "SELECT * FROM employees";
ResultSet rs = stmt.executeQuery(sql);
```

Alternatively, a `PreparedStatement` can be used. This interface gives us the flexibility of specifying parameters with the `?` symbol. It also protects against SQL injection when user input is used by pre-compiling the SQL statement.

```
String sql = "SELECT * FROM employees WHERE age > ? AND location = ?";
PreparedStatement ps = conn.prepareStatement(sql);
ps.setInt(1, 40);
ps.setString(2, "New York");
ResultSet rs = ps.executeQuery();
```

The `Statement` and `PreparedStatement` also have additional methods for sending SQL, including:

- `.execute()` - for any kind of SQL statement. Returns a boolean representing a successful or unsuccessful execution of the query.
- `.executeUpdate()` - for DML statements. Returns an int indicating the number of rows affected.
- `.executeQuery()` - for DQL statements. Returns a `ResultSet` with records from the database.

In addition, the `CallableStatement` interface, created by calling the `prepareCall()` method on a connection object, is used for executing stored procedures. A `CallableStatement` can return one `ResultSet` object or multiple `ResultSet` objects.

**Real World Application**

`Statement` and `PreparedStatement` are widely used in Java applications for various database-related tasks, including:

1. **Data Retrieval**
  - To fetch data from a database by executing `SELECT` queries.
2. **Data Modification**
  - Perform updates, inserts, and deletes on the database using SQL statements.
3. **Batch Processing**
  - When multiple SQL statements need to be executed as a batch, `PreparedStatement` can provide better performance compared to executing individual `Statement` objects.
4. **Parameterized Queries**
  - `PreparedStatement` is commonly used when executing parameterized queries, where the query has placeholders that can be filled with specific values at runtime. This helps prevent SQL injection attacks and improves code readability.

**Implementation**

To create and execute a statement, we follow these steps:

1. Create a database connection using the `DriverManager` class of JDBC.
2. Create a `String` object to represent the desired query you want to execute.
  - For `PreparedStatement`: the query should include `?` in the `String` as placeholders to represent where input values will later be set.
3. Create a `Statement` or `PreparedStatement` using the `Connection` object (call the `createStatement()` or `prepareStatement()` methods to create the `Statement` or `PreparedStatement`, respectively).
  - For `PreparedStatement`: Set values for the placeholders in the prepared statement query.
4. Execute the `Statement` or `PreparedStatement` by calling the `execute()`, `executeUpdate()`, or `executeQuery()` methods.

As a prerequisite, you should have a database established. For clarity, the following examples will assume an established database schema as follows:

```
CREATE SCHEMA JDBCDemo;
 
CREATE TABLE JDBCDemo.EMPLOYEE
(
  ID INT NOT NULL DEFAULT 0,
  FIRST_NAME VARCHAR(100) NOT NULL,
  LAST_NAME VARCHAR(100) NULL,
  STAT_CD TINYINT NOT NULL DEFAULT 0
);
```

Let’s write the above steps in code. Note that although the instructions above include steps for using `Statement` or `PreparedStatement`, we will showcase using `PreparedStatement`, as it is typically more advantageous to use compared to simple `Statement` objects:

### Step 1: Make JDBC Database Connection

```
Connection connection = DriverManager
  .getConnection("jdbc:mysql://localhost:3306/JDBCDemo", "root", "password");
```

### Step 2: Write Your Query

Create a `String` object to represent the query for the `PreparedStatement`

```
String sql = "INSERT INTO EMPLOYEE (ID,FIRST_NAME,LAST_NAME,STAT_CD) VALUES (?,?,?,?)";
```

### Step 3: Create Your Statement

Create a `PreparedStatement` from the `Connection`

```
PreparedStatement pstmt = connection.prepareStatement(sql);
```

Set values for the `PreparedStatement`

```
pstmt.setInt(1, 87); // Insert the value 87 into the first question mark
pstmt.setString(2, "Lokesh"); // Insert the value Lokesh into the second question mark
pstmt.setString(3, "Gupta"); // Insert the value Gupta into the third question mark
pstmt.setInt(4, 5); // Insert the value 5 into the fourth question mark
```

For these setter methods, the first argument is the position of the placeholder to insert into. The second argument is the actual value to insert.

### Step 4: Execute Your Statement

Execute the `PreparedStatement`

```
int affectedRows = pstmt.executeUpdate();
```

Let’s see the whole working example:

```
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
 
public class PreparedStatementDemo 
{
  public static void main(String[] args) 
  {
    Connection connection = null;
    PreparedStatement pstmt = null;
    String sql = "INSERT INTO EMPLOYEE (ID,FIRST_NAME,LAST_NAME,STAT_CD) VALUES (?,?,?,?)";
    try
    {
      connection = DriverManager.getConnection("jdbc:mysql://localhost:3306/JDBCDemo", "root", "password");
       
      pstmt = connection.prepareStatement(sql);
      pstmt.setInt(1, 87);
      pstmt.setString(2, "Lokesh");
      pstmt.setString(3, "Gupta");
      pstmt.setInt(4, 5);
      int affectedRows = pstmt.executeUpdate();
      System.out.println(affectedRows + " row(s) affected !!");
    } 
    catch (Exception e) {
      e.printStackTrace();
    } finally {
      try {
        pstmt.close();
        connection.close();
      } catch (Exception e) {
        e.printStackTrace();
      }
    }
  }
}
```

**Output**:

```
1 row(s) affected !!
```

**Summary**

- The `Statement` interface is used for executing static SQL statements.
- The `PreparedStatement` interface is used for executing pre-compiled SQL statements.
- Once we have the `Connection` object, we can write our SQL and execute it.
- Alternatively, a `PreparedStatement` can be used. This interface gives us the flexibility of specifying parameters with the `?` symbol. It also protects against SQL injection when user input is used by pre-compiling the SQL statement.
- The `Statement` and `PreparedStatement` also have additional methods for sending SQL, including:
  - `.execute()` - for any kind of SQL statement, returns a boolean
  - `.executeUpdate()` - for DML statements, returns an int indicating the number of rows affected
  - `.executeQuery()` - for `SELECT` statements, returns a `ResultSet` containing the query results
- The `CallableStatement` interface is used to execute stored procedures. You create an instance of a `CallableStatement` by calling the `prepareCall()` method on a connection object. A `CallableStatement` can return one `ResultSet` object or multiple `ResultSet` objects.

**Practice Questions**

**1. How do I change the value of parameterized portions of a PreparedStatement string?**

- You cannot parameterize PreparedStatement sql executions, only Statements
- You need to first getString(1) and then setString(1, newValueForString)
- Within the preparedStatement executeUpdate() method you include all values for the parameters.
- You must utilized the appropriate set method associated with the datatype and select the parameter via an index value that starts at 1.

---

## Reading from a Properties File

**Learning Objectives**

After completing this module, associates should be able to:

- Describe JDBC properties files.
- Successfully modify an existing properties file (or create a new one) for the current environment.

**Description**

### JDBC Properties Files

When making a JDBC connection to a database, you may have noticed the code typically looks like this:

```
 DriverManager.getConnection(URL, CONNECTION_USERNAME, CONNECTION_PASSWORD);
```

But where are we getting those values? Up until now, you have probably seen them as plain text Strings. As you can imagine, this is not secure and requires you to change the code anytime the credentials are updated. To solve this problem, developers began to collect all of this information into properties files.

We need to implement the following steps to use a properties file to store our credentials:

1. Create a properties file that contains key-value pairs, where the values are the credentials.
2. In our data access class, we can extract the credentials from the properties file.

To have our credentials be even more secure, we can use our system's environment variables to store the information and have our properties files refer to those variables. This will ensure that the credentials are not in our project code at all.

We need to implement the following steps to use a properties file that refers to environment variables storing our credentials:

1. Create environment variables that contain the information our application will need.
2. Create a properties file that contains key-value pairs, where the values are the names of our environment variables.
3. In our data access class, we can extract the credentials from our system using the properties file.

**Real World Application**

Knowing how to use a properties file for storing database credentials is important for several reasons:

- **Security**: Storing database credentials in a properties file helps enhance security by keeping sensitive information separate from the codebase. It prevents credentials from being hard-coded directly into the source code, reducing the risk of accidental exposure or unauthorized access to sensitive information.
- **Ease of Maintenance**: Using a properties file allows for easy management and updating of database credentials without modifying the application code. Administrators can update the properties file with new credentials or connection details without requiring changes to the deployed application, simplifying maintenance tasks.
- **Flexibility**: Storing database credentials in a properties file provides flexibility in deployment environments. It allows different configurations for development, testing, and production environments by simply updating the properties file for each environment, rather than modifying the application code.
- **Separation of Concerns**: Separating database credentials into a properties file promotes the principle of separation of concerns. It separates configuration details (such as database credentials) from the application logic, making the codebase cleaner and easier to understand.

Overall, knowing how to use a properties file for storing database credentials is a best practice in application development and promotes flexibility, maintainability, and compliance with security standards and regulations.

**Implementation**

The following is an example of how we can use a properties file **without** using environment variables:

#### Step 1: Create your `.properties` file.

A properties file stores information as key-value pairs, each on its own line, and the file has a `.properties` extension. For instance, you might have the following content in a properties file named `application.properties`:

```
URL=jdbc:postgresql://localhost:5432/PubHub
CONNECTION_USERNAME=user
CONNECTION_PASSWORD=password
```

#### Step 2: Extract the Information

Then you can use the `Properties` class and `FileInputStream` class to use these properties in your class.

```
// create a stream from properties file so we can read from it
FileInputStream fileStream = new FileInputStream("pathtopropertiesfile"); 

// create a Properties object and get information from it
Properties properties = new Properties(); 
properties.load(fileStream);

// extract values from the keys into variables
URL = properties.getProperty("URL");    
CONNECTION_PASSWORD = properties.getProperty("CONNECTION_PASSWORD"); 
CONNECTION_USERNAME = properties.getProperty("CONNECTION_USERNAME"); 
```

Great! So this solves some of our problems, but we are still saving our information as plain text. Now it's just in a different kind of file.

**Aside**: If you are using this method to read properties for a web application that will be deployed on a server, you may need to use a different approach. When reading in a file, if you use a relative path, it will be relative to the working directory. This can be unpredictable when it comes to servers, so instead we can use this method in those instances.

```
Properties prop = new Properties();
try {
   InputStream dbProps = ConnectionUtil.class.getClassLoader().getResourceAsStream("database.properties");
   prop.load(dbProps);
} catch (Exception e) {
   LogUtil.logException(e, ConnectionUtil.class);
}
```

The following is an example of how we can use a properties file **and** environment variables:

#### Step 1: Create your environment variables

We can create environment variables and name them `url`, `connectionUsername`, and `connectionPassword`.

- Windows instructions: [https://docs.oracle.com/en/database/oracle/machine-learning/oml4r/1.5.1/oread/administrative-tasks-oracle-machine-learning-r.html#GUID-DD6F9982-60D5-48F6-8270-A27EC53807D0](https://docs.oracle.com/en/database/oracle/machine-learning/oml4r/1.5.1/oread/administrative-tasks-oracle-machine-learning-r.html#GUID-DD6F9982-60D5-48F6-8270-A27EC53807D0)
- Mac OS instructions: [https://phoenixnap.com/kb/set-environment-variable-mac](https://phoenixnap.com/kb/set-environment-variable-mac)

#### Step 2: Refer to our environment variables in the properties file

We use our properties file to store the names of environment variables we want to use in our application. Let's store the names of the environment variables we created in the last step.

```
URL=url
CONNECTION_USERNAME=connectionUsername
CONNECTION_PASSWORD=connectionPassword
```

#### Step 3: Extract the Information

Then in our Java class, we'll use our properties file and the `System.getenv()` method to extract the credentials from our system.

```

    // create a stream from properties file so we can read from it
    FileInputStream fileStream = new FileInputStream("pathtopropertiesfile");

    // create a Properties object and get information from it
    Properties properties = new Properties();
    properties.load(fileStream);
    
    // extract values from keys (the values are the names of our environment variables)
        String url = properties.getProperty("URL"); // the value is "url"
        String password = properties.getProperty("CONNECTION_PASSWORD"); // the value is "connectionPassword"
        String username = properties.getProperty("CONNECTION_USERNAME"); // the value is "connectionUsername"

    // now that we have our environment variable names, let's use those to get their associated values, the actual credentials!
        URL = System.getenv(url);
        CONNECTION_PASSWORD = System.getenv(password);
        CONNECTION_USERNAME = System.getenv(username);
```

And then we should be good to go! Notice that for our application's security, we don't have either the names of the environment variables or our credentials anywhere in our Java code, and the properties file doesn't directly contain our credentials.

**Summary**

- When making a JDBC connection to a database, you have probably seen the connection implemented as plain text Strings. As you can imagine, this is not secure and requires you to change the code anytime our credentials are updated.
- To solve this problem, developers began to collect all of this information into properties files. A properties file stores information as key-value pairs, each on its own line, and the file has a `.properties` extension.
- To have our credentials be even more secure, we can use our system's environment variables to store the information and have our properties files refer to those variables. This will ensure that the credentials are not in our project code at all.

**Practice Questions**

**1. Which is NOT true about a Properties file?**

- Information is stored as key value pairs
- A new properties file must be created every time the password changes
- Key value pairs are each on their own line
- The file has a .properties extension
**2. Which of these is an advantage to using properties files?**

- Uses plain text strings
- Uses hard-coded strings in the Java code
- Automatically updates when the passwords change
- Can modify the file instead of the code

---

## Coding Lab: JDBC

- 
- Curriculum
- Week 5 - JDBC / SQL Intermediate -
- Day 1

Coding Lab: JDBC

Coding Labs are required exercises. Please review the written, asynchronous material or the live lecture for information on completing this activity.

Instructions

Open your CloudIDE workspace by clicking on the button “Open in Cloud IDE”.   Testing Lab: Once the workspace opens, you can run the tests either by clicking the testing flask icon then clicking on the “Run Tests (java)” button or by using the “Run Tests” button at the top of the IDE, as shown in the screenshot. ![image.png](https://codahosted.io/docs/H9ibLHIghv/blobs/bl-19-Gz_bKci/66b3c7dd8792a85e961fcebf01c84a24e9baeaa0581dbcc8d01d9b6db3209db31100f1e1b885209d16340023b00821a869bfc99a115f9005870eb16c2b24c3f3d7656447115521599d9d0a9ca39e998da16137ab5618e72fddf8d479488015d6e6f62ea3) Submitting Lab You no longer need to manually commit your changes. Each time you run the tests, the IDE automatically creates a commit for you if there are new changes detected.   After committing your lab, return here and refresh the curriculum to mark the lab as complete. ![undefined](https://codahosted.io/docs/H9ibLHIghv/blobs/bl-BTXzVpd3c1/f800f68afdd4ced5ec7db92314a45e4cb2d8695f80754e9b376edfce2f9d6afcd54e9d6b95bf521658de3fd6dbf29306fbb71302073b8e239b1a90753da07a8a9a08c9c46be6efb71ebc9d48abec943d2cec796b5098b6df8950e1dd54f73e84f0d025a6) NOTE: All tests must pass AND your activity must be committed to GitHub before you can mark it as complete.

Next

Document

Unable to view unknown file.

Document

Unable to view unknown artifacts.

##### Coding Lab: JDBC

Please rate the topic based on your understanding.

##### Note:

1  − Not understood at all

2  − Poorly understood

3  − Partially understood

4  − Well understood

5  − Very well understood

![Topic not covered icon](https://app.revature.com/assets/images/topic-not-covered.ddeabbba.svg) − Topic not covered

![Book reader icon](https://app.revature.com/assets/images/book-reader.9c90094d.svg) − Topic for self study

##### Coding Lab: JDBC

Kindly execute these commands on terminal, after successful installation of the package "npm i -g revpro_cli"

1.rev_cli configure sheinmail@icloud.com

2.rev_cli open Coding Lab: JDBC

3.rev_cli run Coding Lab: JDBC

4.rev_cli submit Coding Lab: JDBC

After successful execution of above commands, The activity will be completed automatically.

Assessment Submission Confirmation

Are you sure you want to submit your assessment?

##### Quiz Save Confirmation

Saving will exit the quiz. You may resume it from My Activities  My Quizzes page

Quiz Ended Unexpectedly

The time on your quiz ran out. To get a score, you need to submit it.

Quiz version information

This quiz has an updated version. You will have to upgrade and attempt the latest version to continue.

Quiz information

Correct answers were reviewed already. Start option is restricted.

##### Note

Complete a project to access next level questions.

##### Review Confirmation

You will not be able to retake this quiz once you review correct answers. Click Confirm to continue or Cancel to go back.

##### Warning

Correct answers were reviewed already.Start/Save/Submit option is restricted. Sorry.

##### Warning

Quiz :  is In Progress and you have to save/submit it to start this quiz.

Information

You have already started this quiz

Warning

Your quiz is already submitted. You can’t submit/save again.

Warning

This attempt is no longer active because a newer attempt of this quiz was started. Answers saved earlier are kept. We’ll take you back to the start page for next steps.

Warning

This Quiz is already submitted. You cannot resume/start this quiz again.

Warning

You have already reviewed your correct answer. Sorry you should't start/submit/save this quiz again.

Information

Your quiz is not available to take now.

Warning

You have already reached maximum no. of attempt. Sorry you should't start this quiz again.

##### Review Confirmation

You will not be able to retake this quiz once you review correct answers. Click Confirm to continue or Cancel to go back.

##### Review Confirmation

You will not be able to retake this quiz once you review correct answers. Click Confirm to continue or Cancel to go back.

##### Review Confirmation

You will not be able to retake this quiz once you review correct answers. Click Confirm to continue or Cancel to go back.

Information

You cannot view answers while an attempt is in progress. Please submit the in progress attempt before trying to view answers.

##### Information

This quiz is no longer assigned to you. Please choose one of the following options:

Information

This quiz is no longer assigned to you.

Not Connected

We're having trouble connecting to our servers. Please check your internet connection and try again later.

Test Terminated

Your test has been terminated due to a proctoring violation.

The test window lost focus.

You exceeded the allowed limit of  warning(s). This attempt has been recorded and submitted automatically.

Camera Unavailable

Image proctoring violation

Terminating automatically in seconds

Your camera is turned off or blocked, so you can no longer be proctored. Restore it to continue the assessment.

To re-enable the camera

1. Click the padlock (or camera) icon in the browser address bar.
2. Open **Site settings** and set **Camera** to **Allow**.
3. Return here and press the button below.

Warning

You cannot take this test right now, as it is already in progress in another tab

Review Quiz

##### Legend

Correct answer

Wrong answer

Review Code Evaluation

##### Something went wrong!

##### Your mentor details.

##### Res Progress

User not found in Res.

##### Submission Alert

##### Submission Alert

##### Submission Alert

There is a new version of code found in your workspace. You can save the progress done by committing the code in your IDE platform. Do you want to submit project without committing the progress?

##### Please wait...

Your workspace is getting ready. Please close this dialog and try again in a few seconds. If you are getting this message persistently or for too long, please contact support@revature.com.

Scroll

---

## Preventing SQL Injection

**Learning Objectives**

After completing this module, associates should be able to:

- Discuss how SQL injection occurs and the need to prevent it.
- Successfully execute a Java program that prevents SQL injection.

**Description**

Today we'll explore common coding mistakes in Java that lead to a vulnerable application and how to avoid them using the APIs available in the JVM's standard runtime library.

#### How Do Applications Become Vulnerable to SQL Injection?

Injection attacks work because, for many applications, the only way to execute a given computation is to dynamically generate code that is in turn run by another system or component. If, in the process of generating this code, we use untrusted data without proper sanitization, we leave an open door for hackers to exploit.

This statement may sound a bit abstract, so let's take a look at how this happens in practice with a textbook example:

```
public List<AccountDTO>
  unsafeFindAccountsByCustomerId(String customerId)
  throws SQLException {
    // UNSAFE !!! DON'T DO THIS !!!
    String sql = "select "
      + "customer_id, acc_number, branch_id, balance "
      + "from Accounts where customer_id = '"
      + customerId 
      + "'";
    Connection c = dataSource.getConnection();
    ResultSet rs = c.createStatement().executeQuery(sql);
    // ...
}
```

The problem with this code is obvious: we've put the customerId’s value into the query with no validation at all. Nothing bad will happen if we're sure that this value will only come from trusted sources, but can we really be that sure?

Let's imagine that this function is used in a REST API implementation for an account resource. Exploiting this code is trivial: all we have to do is send a value that, when concatenated with the fixed part of the query, changes its intended behavior:

```
curl -X GET \
  'http://localhost:8080/accounts?customerId=abc%27%20or%20%271%27=%271' \
```

Assuming the customerId parameter value goes unchecked until it reaches our function, here's what we'd receive:

```
abc' or '1' = '1
```

When we join this value with the fixed part, we get the final SQL statement that will be executed:

```
select customer_id, acc_number, branch_id, balance
  from Accounts where customer_id = 'abc' or '1' = '1'
```

The expression `1 = 1` will always return true, and when `true` is returned in a `WHERE` clause, all records are returned.

A smart developer (aren't we all?) would now be thinking: “That's silly! I'd never use string concatenation to build a query like this.” Not so fast… This canonical example is silly indeed, but there are situations where we might still need to do it:

- Complex queries with dynamic search criteria: adding UNION clauses depending on user-supplied criteria
- Dynamic grouping or ordering: REST APIs used as a backend to a GUI data table

#### Prevention Techniques

Now that we know what SQL injection is, let's see how we can protect our code from this kind of attack. Here we're focusing on a couple of very effective techniques available in Java and other JVM languages, but similar concepts are available in other environments, such as PHP, .Net, Ruby, and so forth.

#### Parameterized Queries

This technique consists of using prepared statements with the question mark placeholder (“?”) in our queries whenever we need to insert a user-supplied value. This is very effective and, unless there's a bug in the JDBC driver's implementation, is immune to exploits.

Let's rewrite our example function to use this technique:

```
public List<AccountDTO> safeFindAccountsByCustomerId(String customerId)
  throws Exception {
    
    String sql = "select "
      + "customer_id, acc_number, branch_id, balance from Accounts "
      + "where customer_id = ?";
    
    Connection c = dataSource.getConnection();
    PreparedStatement p = c.prepareStatement(sql);
    p.setString(1, customerId);
    ResultSet rs = p.executeQuery(); 
    // omitted - process rows and return an account list
}
```

Here we've used the prepareStatement() method available in the Connection instance to get a PreparedStatement. This interface extends the regular Statement interface with several methods that allow us to safely insert user-supplied values in a query before executing it.

```
[DEBUG][SQL] select
  account0_.id as id1_0_,
  account0_.acc_number as acc_numb2_0_,
  account0_.balance as balance3_0_,
  account0_.branch_id as branch_i4_0_,
  account0_.customer_id as customer5_0_ 
from accounts account0_ 
where account0_.customer_id=?
```

As expected, the ORM layer creates a prepared statement using a placeholder for the customerId parameter. This is the same as what we've done in the plain JDBC case – but with a few statements less, which is nice.

As a bonus, this approach usually results in a better-performing query since most databases can cache the query plan associated with a prepared statement.

Please note that this approach only works for placeholders used as values. For instance, we can't use placeholders to dynamically change the name of a table:

```
// This WILL NOT WORK !!!
PreparedStatement p = c.prepareStatement("select count(*) from ?");
p.setString(1, tableName);
```

The main reason behind this is the very nature of a prepared statement: database servers use them to cache the query plan required to pull the result set, which usually is the same for any possible value. This is not true for table names and other constructs available in the SQL language, such as columns used in an ORDER BY clause.

#### User Data Sanitization

Data sanitization is a technique of applying a filter to user-supplied data so it can be safely used by other parts of our application. A filter's implementation may vary a lot, but we can generally classify them into two types: whitelists and blacklists.

Blacklists, which consist of filters that try to identify an invalid pattern, are usually of little value in the context of SQL injection prevention – but not for detection! More on this later.

Whitelists, on the other hand, work particularly well when we can define exactly what is considered valid input.

Let's enhance our safeFindAccountsByCustomerId method so now the caller can also specify the column used to sort the result set. Since we know the set of possible columns, we can implement a whitelist using a simple set and use it to sanitize the received parameter:

```
private static final Set<String> VALID_COLUMNS_FOR_ORDER_BY
  = Collections.unmodifiableSet(Stream
      .of("acc_number", "branch_id", "balance")
      .collect(Collectors.toCollection(HashSet::new)));

public List<AccountDTO> safeFindAccountsByCustomerId(
  String customerId,
  String orderBy) throws Exception { 
    String sql = "select "
      + "customer_id, acc_number, branch_id, balance from Accounts "
      + "where customer_id = ? ";
    if (VALID_COLUMNS_FOR_ORDER_BY.contains(orderBy)) {
        sql = sql + " order by " + orderBy;
    } else {
        throw new IllegalArgumentException("Nice try!");
    }
    Connection c = dataSource.getConnection();
    PreparedStatement p = c.prepareStatement(sql);
    p.setString(1, customerId);
    // ... result set processing omitted
}
```

Here, we're combining the prepared statement approach and a whitelist used to sanitize the orderBy argument. The final result is a safe string with the final SQL statement. In this simple example, we're using a static set, but we could also have used database metadata functions to create it.

#### Are We Safe Now?

Let's assume that we've used parameterized queries and/or whitelists everywhere. Can we now go to our manager and guarantee we're safe?

Well… not so fast; there are other aspects we must consider:

- Stored Procedures: These are also prone to SQL injection issues; whenever possible, please apply sanitization even to values that will be sent to the database via prepared statements.
- Triggers: Same issue as with procedure calls, but even more insidious because sometimes we have no idea they're there.
- Insecure Direct Object References: Even if our application is SQL injection-free, there's still a risk associated with this vulnerability category – the main point here is related to different ways an attacker can trick the application into returning records they were not supposed to access – there's a good cheat sheet on this topic available at OWASP's GitHub repository.

In short, our best option here is caution. Many organizations nowadays use a “red team” exactly for this. Let them do their job, which is to find any remaining vulnerabilities.

#### Damage Control Techniques

As a good security practice, we should always implement multiple defense layers – a concept known as defense in depth. The main idea is that even if we're unable to find all possible vulnerabilities in our code – a common scenario when dealing with legacy systems – we should at least try to limit the damage an attack could inflict.

Of course, this would be a topic for a whole article or even a book, but let's name a few measures:

- Apply the principle of least privilege: Restrict as much as possible the privileges of the account used to access the database.
- Use database-specific methods available in order to add an additional protection layer; for example, the H2 Database has a session-level option that disables all literal values in SQL queries.
- Use short-lived credentials: Make the application rotate database credentials often.
- Log everything: If the application stores customer data, this is a must; there are many solutions available that integrate directly with the database or work as a proxy, so in case of an attack we can at least assess the damage.
- Use WAFs (Web Application Firewalls) or similar intrusion detection solutions: those are the typical blacklist examples – usually, they come with a sizeable database of known attack signatures and will trigger a programmable action upon detection. Some also include in-JVM agents that can detect intrusions by applying instrumentation – the main advantage of this approach is that any eventual vulnerability becomes much easier to fix since we'll have a full stack trace available.

**Real World Application**

SQL Injection vulnerabilities can be found in various Java applications that use JDBC to interact with databases. Some real-world scenarios where SQL Injection attacks can occur include:

1. Web Applications
  - Web applications that accept user input for generating dynamic SQL queries, such as search forms, user authentication, or data filtering, are particularly susceptible to SQL Injection attacks.
2. E-commerce Systems
  - Online stores that handle customer data, process transactions, or manage inventory should carefully validate and sanitize user input to prevent SQL Injection attacks that could compromise sensitive information.
3. Content Management Systems
  - CMS platforms that allow user-generated content or provide administrative interfaces are potential targets for SQL Injection attacks. Proper input validation and parameterization are crucial to preventing unauthorized access or data manipulation.

#### Real-world SQL injection examples

- In 2008, payment processor Heartland Payment Systems was hacked via SQL injection, resulting in over $130 million in losses. The attackers stole a whopping 130 million credit card numbers in one of the biggest data breaches of credit card data in history.
- In 2014, a hacker gang collected over 1.2 billion unique IDs and password combinations from over 420,000 websites across the internet. The Russian hacker group used SQL injections to command databases to reveal and dump their contents.
- UK telecom giant TalkTalk came under fire in 2015 for weak web security that compromised hundreds of thousands of customers’ personal information. Even though SQL security risks were well-known at the time, the company was helpless against the attack.
- In an SQL injection example that concerns the everyday gamer, Epic Games had its forums hacked in 2016, resulting in the leak of 800,000 user accounts. SQL injections targeted the popular online message board software vBulletin, which has become infamous for its vulnerability to SQL exploits. In general, SQL injection attacks are spreading through the gaming industry like wildfire.

#### Breaches Enabled by SQL Injection

- GhostShell attack—hackers from the APT group Team GhostShell targeted 53 universities using SQL injection and stole and published 36,000 personal records belonging to students, faculty, and staff.
- Turkish government—another APT group, the RedHack collective, used SQL injection to breach the Turkish government website and erase debts to government agencies.
- 7-Eleven breach—a team of attackers used SQL injection to penetrate corporate systems at several companies, primarily the 7-Eleven retail chain, stealing 130 million credit card numbers.
- HBGary breach—hackers related to the Anonymous activist group used SQL injection to take down the IT security company’s website. The attack was a response to HBGary's CEO publicizing that he had names of Anonymous organization members.

#### Notable SQL Injection Vulnerabilities

- Tesla vulnerability—in 2014, security researchers publicized that they were able to breach the website of Tesla using SQL injection, gain administrative privileges, and steal user data.
- Cisco vulnerability—in 2018, a SQL injection vulnerability was found in Cisco Prime License Manager. The vulnerability allowed attackers to gain shell access to systems on which the license manager was deployed. Cisco has patched the vulnerability.
- Fortnite vulnerability—Fortnite is an online game with over 350 million users. In 2019, a SQL injection vulnerability was discovered that could let attackers access user accounts. The vulnerability was patched.

**Implementation**

#### Using Prepared Statements

This lab covers the following topics:

- Overview of Prepared Statements
- Creating a PreparedStatement Object
- Supplying Values for PreparedStatement Parameters

#### Overview of Prepared Statements

Sometimes it is more convenient to use a PreparedStatement object for sending SQL statements to the database. This special type of statement is derived from the more general class, Statement, that you already know.

If you want to execute a Statement object many times, it usually reduces execution time to use a PreparedStatement object instead.

The main feature of a PreparedStatement object is that, unlike a Statement object, it is given a SQL statement when it is created. The advantage of this is that in most cases, this SQL statement is sent to the DBMS right away, where it is compiled. As a result, the PreparedStatement object contains not just a SQL statement but a SQL statement that has been precompiled. This means that when the PreparedStatement is executed, the DBMS can run the PreparedStatement SQL statement without having to compile it first.

Although you can use PreparedStatement objects for SQL statements with no parameters, you will probably use them most often for SQL statements that take parameters. The advantage of using SQL statements that take parameters is that you can use the same statement and supply it with different values each time you execute it. Examples of this are in the following sections.

However, the most important advantage of prepared statements is that they help prevent SQL injection attacks. SQL injection is a technique to maliciously exploit applications that use client-supplied data in SQL statements. Attackers trick the SQL engine into executing unintended commands by supplying specially crafted string input, thereby gaining unauthorized access to a database to view or manipulate restricted data. SQL injection techniques all exploit a single vulnerability in the application: incorrectly validated or non-validated string literals are concatenated into a dynamically built SQL statement and interpreted as code by the SQL engine. Prepared statements always treat client-supplied data as content of a parameter and never as a part of an SQL statement. See the section SQL Injection in Database PL/SQL Language Reference, part of Oracle Database documentation, for more information.

The following method, CoffeesTable.updateCoffeeSales, stores the number of pounds of coffee sold in the current week in the SALES column for each type of coffee and updates the total number of pounds of coffee sold in the TOTAL column for each type of coffee:

```
  public void updateCoffeeSales(HashMap<String, Integer> salesForWeek) throws SQLException {
    String updateString =
      "update COFFEES set SALES = ? where COF_NAME = ?";
    String updateStatement =
      "update COFFEES set TOTAL = TOTAL + ? where COF_NAME = ?";

    try (PreparedStatement updateSales = con.prepareStatement(updateString);
         PreparedStatement updateTotal = con.prepareStatement(updateStatement))
    
    {
      con.setAutoCommit(false);
      for (Map.Entry<String, Integer> e : salesForWeek.entrySet()) {
        updateSales.setInt(1, e.getValue().intValue());
        updateSales.setString(2, e.getKey());
        updateSales.executeUpdate();

        updateTotal.setInt(1, e.getValue().intValue());
        updateTotal.setString(2, e.getKey());
        updateTotal.executeUpdate();
        con.commit();
      }
    } catch (SQLException e) {
      JDBCTutorialUtilities.printSQLException(e);
      if (con != null) {
        try {
          System.err.print("Transaction is being rolled back");
          con.rollback();
        } catch (SQLException excep) {
          JDBCTutorialUtilities.printSQLException(excep);
        }
      }
    }
  }

```

#### Creating a PreparedStatement Object

The following creates a PreparedStatement object that takes two input parameters:

```
    String updateString =
      "update COFFEES " + "set SALES = ? where COF_NAME = ?";
        // ...
    PreparedStatement updateSales = con.prepareStatement(updateString);
```

#### Supplying Values for PreparedStatement Parameters

You must supply values in place of the question mark placeholders (if there are any) before you can execute a PreparedStatement object. Do this by calling one of the setter methods defined in the PreparedStatement class. The following statements supply the two question mark placeholders in the PreparedStatement named updateSales:

```
updateSales.setInt(1, e.getValue().intValue());
updateSales.setString(2, e.getKey());
```

The first argument for each of these setter methods specifies the question mark placeholder. In this example, setInt specifies the first placeholder and setString specifies the second placeholder.

After a parameter has been set with a value, it retains that value until it is reset to another value or the method clearParameters is called. Using the PreparedStatement object updateSales, the following code fragment illustrates reusing a prepared statement after resetting the value of one of its parameters and keeping the other one the same:

```
// changes SALES column of French Roast to 100

updateSales.setInt(1, 100);
updateSales.setString(2, "French_Roast");
updateSales.executeUpdate();

// changes SALES column of Espresso row to 100
// (the first parameter stayed 100, and the second
// parameter was reset to "Espresso")

updateSales.setString(2, "Espresso");
updateSales.executeUpdate();
```

#### Using Loops to Set Values

You can often make coding easier by using a for loop or a while loop to set values for input parameters.

The CoffeesTable.updateCoffeeSales method uses a for-each loop to repeatedly set values in the PreparedStatement objects updateSales and updateTotal:

```
for (Map.Entry<String, Integer> e : salesForWeek.entrySet()) {

updateSales.setInt(1, e.getValue().intValue());
updateSales.setString(2, e.getKey());
// ...
}

The method CoffeesTable.updateCoffeeSales takes one argument, a HashMap. Each element in the HashMap argument contains the name of one type of coffee and the number of pounds of that type of coffee sold during the current week. The for-each loop iterates through each element of the HashMap argument and sets the appropriate question mark placeholders in updateSales and updateTotal.

### Executing PreparedStatement Objects

As with Statement objects, to execute a PreparedStatement object, call an execute statement: executeQuery if the query returns only one ResultSet (such as a SELECT SQL statement), executeUpdate if the query does not return a ResultSet (such as an UPDATE SQL statement), or execute if the query might return more than one ResultSet object. Both PreparedStatement objects in CoffeesTable.updateCoffeeSales(HashMap<String, Integer>) contain UPDATE SQL statements, so both are executed by calling executeUpdate:

```java
updateSales.setInt(1, e.getValue().intValue());
updateSales.setString(2, e.getKey());
updateSales.executeUpdate();

updateTotal.setInt(1, e.getValue().intValue());
updateTotal.setString(2, e.getKey());
updateTotal.executeUpdate();
con.commit();
```

No arguments are supplied to executeUpdate when they are used to execute updateSales and updateTotal; both PreparedStatement objects already contain the SQL statement to be executed.

Note: At the beginning of CoffeesTable.updateCoffeeSales, the auto-commit mode is set to false:

```
con.setAutoCommit(false);
```

Consequently, no SQL statements are committed until the method commit is called. For more information about the auto-commit mode, see Transactions.

Return Values for the executeUpdate Method Whereas executeQuery returns a ResultSet object containing the results of the query sent to the DBMS, the return value for executeUpdate is an int value that indicates how many rows of a table were updated. For instance, the following code shows the return value of executeUpdate being assigned to the variable n:

```
updateSales.setInt(1, 50);
updateSales.setString(2, "Espresso");
int n = updateSales.executeUpdate();
// n = 1 because one row had a change in it
```

The table COFFEES is updated; the value 50 replaces the value in the column SALES in the row for Espresso. That update affects one row in the table, so n is equal to 1.

When the method executeUpdate is used to execute a DDL (data definition language) statement, such as when creating a table, it returns the int value of 0. Consequently, in the following code fragment, which executes the DDL statement used to create the table COFFEES, n is assigned a value of 0:

```
// n = 0
int n = executeUpdate(createTableCoffees); 
```

Note that when the return value for executeUpdate is 0, it can mean one of two things:

1. The statement executed was an update statement that affected zero rows.
2. The statement executed was a DDL statement.

**Summary**

- SQL Injection attacks work because, for many applications, the only way to execute a given computation is to dynamically generate code that is, in turn, run by another system or component.
- If we use untrusted data without proper sanitization while generating this code, we leave an open door for hackers to exploit.
- Some techniques for preventing SQL injection include:
  - Parameterized queries
  - User data sanitization
- Other factors to consider:
  - Stored Procedures: These are also prone to SQL Injection issues; whenever possible, please apply sanitation even to values that will be sent to the database via prepared statements.
  - Triggers: The same issue exists with procedure calls, but it can be even more insidious because we sometimes have no idea they are there.
  - Insecure Direct Object References: Even if our application is SQL Injection-free, there is still risk associated with this vulnerability category. The main point here is related to different ways an attacker can trick the application into returning records they were not supposed to access. A good cheat sheet on this topic is available at OWASP's GitHub repository.
- Some damage control techniques:
  - Apply the principle of least privilege: Restrict the privileges of the account used to access the database as much as possible.
  - Use database-specific methods available to add an additional protection layer; for example, the H2 Database has a session-level option that disables all literal values in SQL Queries.
  - Use short-lived credentials: Make the application rotate database credentials frequently.
  - Log everything: If the application stores customer data, this is essential. There are many solutions available that integrate directly with the database or work as a proxy, so in case of an attack, we can at least assess the damage.
  - Use WAFs or similar intrusion detection solutions: These are typical blacklist examples; usually, they come with a sizeable database of known attack signatures and will trigger a programmable action upon detection. Some also include in-JVM agents that can detect intrusions by applying instrumentation—the main advantage of this approach is that any eventual vulnerability becomes much easier to fix since we will have a full stack trace available.

**Practice Questions**

**1. Using string concatenation with untrusted input to build SQL queries can lead to SQL injection vulnerabilities.**

- True
- False
**2. For inserting user-supplied values into a WHERE clause, which approach is most effective at preventing SQL injection (assuming a correct JDBC driver)?**

- Escaping quotes manually and concatenating strings
- Building SQL with String.format using validated input
- Using PreparedStatement with parameter placeholders (?)
- Disabling auto-commit before executing the query
**3. Which statement about PreparedStatement placeholders is TRUE?**

- They can be used for any token in SQL, including table names
- They are for values only; they cannot replace identifiers like table or column names
- They only work for numeric values, not strings
- They are slower than Statement for repeated execution
**4. What does the return value of executeUpdate(...) represent for UPDATE statements?**

- An int indicating how many rows were affected
- A ResultSet containing the updated rows
- Always 0 unless auto-commit is disabled
- A boolean indicating success or failure
**5. Blacklist-based input filters are generally more effective than whitelists for preventing SQL injection.**

- False
- True
**6. In the code p.setString(1, customerId); what does the first argument (1) denote?**

- The number of parameters in the SQL statement
- The JDBC type of the parameter
- The column index in the result set
- The 1-based position of the placeholder to bind in the PreparedStatement

---

## Sql Injection

## Cumulative for the SQL Injection

**Prerequisites and Learning Objectives**

## Prerequisites and Learning Objectives for SQL Injection

### Prerequisites

- Topic: Simple and PreparedStatement

### Learning Objectives

- Define SQL Injection
- Understand the importance of preventing SQL Injection
- Identify what tools the JDBC API offers us to prevent this
- Learn how to mitigate any risk of SQL Injection when implementing DAO

**Description**

## Description for SQL Injection

SQL Injection is a common security vulnerability that occurs when untrusted user input is included directly in SQL queries without proper sanitization or parameterization. When using JDBC (Java Database Connectivity) to interact with databases, it is crucial to be aware of and mitigate the risk of SQL Injection.

An SQL Injection attack allows malicious users to manipulate or execute unintended SQL queries, potentially leading to unauthorized access, data leakage, or data corruption. It is important to properly validate and sanitize user input before including it in SQL queries to prevent such attacks.

**Real World Application**

## Real World Application for SQL Injection

SQL Injection vulnerabilities can be found in various Java applications that use JDBC to interact with databases. Some real-world scenarios where SQL Injection attacks can occur include:

1. Web Applications

- Web applications that accept user input for generating dynamic SQL queries, such as search forms, user authentication, or data filtering, are particularly susceptible to SQL Injection attacks.

1. E-commerce Systems

- Online stores that handle customer data, process transactions, or manage inventory should carefully validate and sanitize user input to prevent SQL Injection attacks that could compromise sensitive information.

1. Content Management Systems

- CMS platforms that allow user-generated content or provide administrative interfaces are potential targets for SQL Injection attacks. Proper input validation and parameterization are crucial to prevent unauthorized access or data manipulation.

### Mitigation of SQL vulnerabilities:

1. Parameterized Queries

- Instead of concatenating user input directly into SQL queries, use parameterized queries with placeholders for dynamic values. This ensures that user input is treated as data rather than executable code.

1. Input Validation and Sanitization

- Validate and sanitize user input before using it in SQL queries. Apply appropriate input validation techniques, such as whitelisting, to ensure that only expected values are accepted.

1. Stored Procedures

- Consider using stored procedures or prepared statements to encapsulate SQL logic. These provide an extra layer of security by separating the code from user input.

1. Least Privilege Principle

- Ensure that the database user account used by the application has the minimum required privileges. Restricting access rights helps limit the potential impact of a successful SQL Injection attack.

1. Regular Updates and Security Patches

- Keep the JDBC driver and database software up-to-date to benefit from the latest security fixes and improvements.

**Implementation**

## Implementation for SQL Injection

Once again, let's observe the `Statement` and `PreparedStatement` in Java, looking at the two examples from our implementation of our DAO from the previous topic. **Please make sure to read through the comments within each method explaining the code's implementation** - We will focus on the Create Operation using a `PreparedStatement` in the `createMember()` method - We will focus on the Read Operation using a `Statement` in the `findAllMembers()` method

```
public class MemberDaoImpl implements MemberDao {

    @Override
    public Member createMember(Member newMember) {
        try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()){

            // Thanks to our use of PreparedStatement and parameterized queries, we can ensure user input is treated as data rather than executable code. We could take this a step further with Input Validation and Sanitization within the business logic of the Services.
            String sql = "insert into members (email, password, full_name, experience_months, registration_date) values (?,?,?,?,?)"; 

            // PreparedStatement requires a parameterized query
            PreparedStatement ps = conn.prepareStatement(sql);

            ps.setString(2, newMember.getPassword()); 
            ps.setString(1, newMember.getEmail());
            ps.setString(3, newMember.getFullName());
            ps.setInt(4, newMember.getExperienceMonths());
            ps.setDate(5, newMember.getRegistrationDate());

            int checkInsert = ps.executeUpdate(); 

            if (checkInsert == 0) {
                throw new ResourcePersistenceException("Member was not entered into the database.");
            }

            return newMember;

        } catch (SQLException e) {
            e.printStackTrace();
            return null;
        }
    }

    @Override
    public List<Member> findAllMembers() {
        try (Connection conn = ConnectionFactory.getConnectionFactory().getConnection()) {
            List<Member> members = new LinkedList<>();

            // Luckily, there is no user input given to the following code, so it's safe to execute the following SQL query through the use of a simple Statement. However, it is still important to be mindful of the information that these queries can reveal and who should have access to them.
            String sql = "select * from members"; 

            Statement s = conn.createStatement(); 
            ResultSet rs = s.executeQuery(sql);

            while (rs.next()) { 
                Member member = new Member();

                member.setEmail(rs.getString("email"));
                member.setFullName(rs.getString("full_name"));
                member.setExperienceMonths(rs.getInt("experience_months"));
                member.setRegistrationDate(rs.getDate("registration_date"));
                member.setPassword(rs.getString("password"));

                members.add(member);
            }

            return members;

        } catch (SQLException e) {
            e.printStackTrace();
            return null;
        }
    }
    // remaining code left out...
}
```

**Summary**

## Summary for SQL Injection

SQL Injection vulnerabilities are a significant security risk in Java applications that use JDBC for database interactions. By following best practices such as parameterized queries, input validation, and sanitization, developers can prevent SQL Injection attacks. It is crucial to carefully handle user input and use secure coding practices to ensure the integrity and confidentiality of data. Regular updates and security patches for JDBC drivers and database software further strengthen the application's defenses against SQL Injection attacks.

**Practice Questions**

**1. Which of the following is NOT a method we can use to prevent SQL Injection.**

- Parameterized Queries
- Input Validation & Sanitization
- String Concatenation
- Least privilege principle

---