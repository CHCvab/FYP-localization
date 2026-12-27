<?php
session_start();
include "connection.php";

/* SEARCH */
$search = $_GET['search'] ?? '';

/* DELETE */
if(isset($_GET['delete'])){

    $id = $_GET['delete'];

    $db_exec("DELETE FROM users WHERE id=?", [$id], "s");

    header("Location: lecturer_admin.php");
    exit();
}

/* ADD */
if(isset($_POST['add_lecturer'])){

    $lecturer_id = $_POST['lecturer_id'];
    $name = $_POST['name'];
    $email = $_POST['email'];
    $phone = $_POST['phone'];
    $address = $_POST['address'];
    $password = $_POST['password'];

    // insert into users table
    $db_exec("INSERT INTO users(name,email,phone,address,password,role) VALUES(?,?,?,?,?,'lecturer')", [$name,$email,$phone,$address,$password], "sssss");

    // get auto id from users table
    $user_id = $conn->insert_id;

    // insert into lecturers table
    $db_exec("INSERT INTO lecturers(id, lecturer_id, faculty) VALUES(?,?,'FIST')", [$user_id,$lecturer_id], "is");

    header("Location: lecturer_admin.php");
    exit();
}

/* EDIT */
/* EDIT */
$edit = null;

if(isset($_GET['edit'])){

    $id = $_GET['edit'];

    $editQuery = db_select("SELECT users.*, lecturers.lecturer_id FROM users LEFT JOIN lecturers ON users.id = lecturers.id WHERE users.id = ?", [$id], "s");

    $edit = $editQuery->fetch_assoc();
}

/* UPDATE */
if(isset($_POST['update_lecturer'])){

    $id       = $_POST['id'];
    $name     = $_POST['name'];
    $email    = $_POST['email'];
    $phone    = $_POST['phone'];
    $address  = $_POST['address'];
    $password = $_POST['password'];

    $db_exec("
        UPDATE users
        SET
        name=?,
        email=?,
        phone=?,
        address=?,
        password=?
        WHERE id=?
    ", [$name,$email,$phone,$address,$password,$id], "ssssss");

    header("Location: lecturer_admin.php");
    exit();
}

/* DISPLAY */
/* DISPLAY */
$sql = "
SELECT users.*, lecturers.lecturer_id
FROM users
LEFT JOIN lecturers
ON users.id = lecturers.id
WHERE users.role='lecturer'
";

$params = [];
$types = '';

if($search != ''){
    $sql .= "
    AND (
        users.name LIKE ?
        OR users.email LIKE ?
        OR lecturers.lecturer_id LIKE ?
    )";
    $search_like = '%' . $search . '%';
    $params[] = $search_like;
    $params[] = $search_like;
    $params[] = $search_like;
    $types .= 'sss';
}

$sql .= " ORDER BY users.id DESC";

$result = db_select($sql, $params, $types);
?>

<!DOCTYPE html>
<html>

<head>

<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">

<title>Lecturer Management</title>

<link href="https://fonts.googleapis.com/css2?family=Poppins:wght@300;400;500;600;700&display=swap" rel="stylesheet">

<style>


*{
    margin:0;
    padding:0;
    box-sizing:border-box;
}

body{
    font-family:'Poppins',sans-serif;
    background:#edf4fb;
    display:flex;
}

/* SIDEBAR */

.sidebar{
    width:260px;
    background:white;
    min-height:100vh;
    padding:25px 20px;
    position:fixed;
    left:0;
    top:0;
    display:flex;
    flex-direction:column;
    justify-content:space-between;
}

.logo{
    width:55px;
    height:55px;
    background:#2962ff;
    border-radius:18px;
    display:flex;
    align-items:center;
    justify-content:center;
    color:white;
    font-size:24px;
    margin-bottom:20px;
}

.sidebar h2{
    font-size:18px;
    margin-bottom:35px;
    color:#0f172a;
}

.menu a{
    display:flex;
    align-items:center;
    gap:12px;
    padding:14px 16px;
    margin-bottom:10px;
    text-decoration:none;
    color:#1e293b;
    border-radius:16px;
    font-size:15px;
    transition:0.2s;
}

.menu a:hover,
.menu a.active{
    background:#2962ff;
    color:white;
}

.profile-box{
    background:#f8fafc;
    border-radius:18px;
    padding:16px;
    display:flex;
    align-items:center;
    gap:12px;
    margin-top:40px;
}

.profile-circle{
    width:48px;
    height:48px;
    border-radius:50%;
    background:#2962ff;
    color:white;
    display:flex;
    align-items:center;
    justify-content:center;
    font-size:22px;
}

.profile-box h4{
    font-size:16px;
}

.profile-box p{
    font-size:13px;
    color:#64748b;
}

/* MAIN */

.main{
    margin-left:260px;
    width:calc(100% - 260px);
    padding:25px;
}

/* TOP */

.top-card{
    background:white;
    border-radius:24px;
    padding:28px;
    display:flex;
    justify-content:space-between;
    align-items:center;
    margin-bottom:25px;
}

.top-card h1{
    font-size:24px;
    margin-bottom:6px;
}

.top-card p{
    font-size:14px;
    color:#64748b;
}

.logout-btn{
    background:#2962ff;
    color:white;
    text-decoration:none;
    padding:13px 24px;
    border-radius:16px;
    font-weight:bold;
    font-size:14px;
}

/* SECTION */

.section{
    background:white;
    border-radius:24px;
    padding:28px;
}

.section h2{
    font-size:22px;
    margin-bottom:6px;
}

.section p{
    font-size:14px;
    color:#64748b;
    margin-bottom:20px;
}

/* FORM */

form{
    width:100%;
}

.form-grid{
    display:grid;
    grid-template-columns:repeat(auto-fit,minmax(220px,1fr));
    gap:16px;
    margin-bottom:20px;
}

.form-grid input{
    padding:13px 15px;
    border:1px solid #dbe2ea;
    border-radius:16px;
    font-size:14px;
    outline:none;
}

.form-grid input:focus{
    border-color:#2962ff;
}

.add-btn{
    background:#2962ff;
    color:white;
    border:none;
    padding:13px 22px;
    border-radius:16px;
    font-size:14px;
    font-weight:bold;
    cursor:pointer;
}

.cancel-btn{
    background:#e2e8f0;
    color:black;
    padding:13px 22px;
    border-radius:16px;
    text-decoration:none;
    font-size:14px;
    font-weight:bold;
}

/* SEARCH */

.search-box{
    margin-top:20px;
    margin-bottom:20px;
}

.filter-row{
    display:flex;
    gap:16px;
    align-items:center;
    flex-wrap:wrap;
}

.filter-row input{
    width:260px;
    padding:13px 15px;
    border:1px solid #dbe2ea;
    border-radius:16px;
    background:#fff;
    font-size:14px;
    outline:none;
}

.search-btn{
    background:#2962ff;
    color:white;
    border:none;
    padding:13px 22px;
    border-radius:16px;
    font-size:14px;
    font-weight:bold;
    cursor:pointer;
}

.reset-btn{
    background:#eef2f7;
    color:#111827;
    padding:13px 20px;
    border-radius:16px;
    text-decoration:none;
    font-size:14px;
    font-weight:bold;
}

/* TABLE */

.table-box{
    overflow-x:auto;
}

table{
    width:100%;
    border-collapse:collapse;
    overflow:hidden;
    border-radius:18px;
}

th{
    background:#2962ff;
    color:white;
    padding:14px;
    font-size:14px;
}

td{
    padding:14px;
    border-bottom:1px solid #edf2f7;
    text-align:center;
    font-size:14px;
}

tr:hover{
    background:#f8fbff;
}

.action-btn{
    text-decoration:none;
    font-weight:bold;
    margin:0 5px;
}

.edit-btn{
    color:#2962ff;
}

.delete-btn{
    color:red;
}


</style>

</head>

<body>

<!-- SIDEBAR -->

<div class="sidebar">

    <div>

        <h2>Admin Panel</h2>

        <div class="menu">

            <a href="admin.php">Overview</a>

            <a href="attendance_admin.php">Attendance</a>

            <a href="student_admin.php">Student</a>

            <a href="lecturer_admin.php" class="active">Lecturer</a>

            <a href="subject_admin.php">Subject</a>

            <a href="timetable_admin.php">Timetable</a>

        </div>

    </div>

</div>

<!-- MAIN -->

<div class="main">

    <!-- TOP -->

    <div class="top-card">

        <div>
            <h1>Lecturer Management</h1>
            <p>Manage lecturer information here.</p>
        </div>

        <a href="logout.php" class="logout-btn">
            Logout
        </a>

    </div>

    <!-- SECTION -->

    <div class="section">

        <h2>Lecturer Record</h2>

        <p>Add, edit, search and manage lecturer details.</p>

        <!-- FORM -->

        <form method="POST">

        <?php if($edit){ ?>

        <input type="hidden" name="id"
        value="<?php echo $edit['id']; ?>">

        <div class="form-grid">

            <input type="text" 
            name="lecturer_id" 
            value="<?php echo $edit['lecturer_id']; ?>" 
            required>

            <input type="text"
            name="name"
            value="<?php echo $edit['name']; ?>"
            required>

            <input type="email"
            name="email"
            value="<?php echo $edit['email']; ?>"
            required>

            <input type="text"
            name="phone"
            value="<?php echo $edit['phone']; ?>"
            required>

            <input type="text"
            name="address"
            value="<?php echo $edit['address']; ?>"
            required>

            <input type="text"
            name="password"
            value="<?php echo $edit['password']; ?>"
            required>

        </div>

        <button type="submit"
        name="update_lecturer"
        class="add-btn">
        Update Lecturer
        </button>

        <a href="lecturer_admin.php"
        class="reset-btn"
        style="display:inline-flex;">
        Cancel
        </a>

        <?php } else { ?>

        <div class="form-grid">

            <input type="text" 
            name="lecturer_id" 
            placeholder="Lecturer ID" 
            required>

            <input type="text"
            name="name"
            placeholder="Lecturer Name"
            required>

            <input type="email"
            name="email"
            placeholder="Email"
            required>

            <input type="text"
            name="phone"
            placeholder="Phone Number"
            required>

            <input type="text"
            name="address"
            placeholder="Address"
            required>

            <input type="text"
            name="password"
            placeholder="Password"
            required>

        </div>

        <button type="submit"
        name="add_lecturer"
        class="add-btn">
        Add Lecturer
        </button>

        <?php } ?>

        </form>

        <!-- SEARCH -->

        <div class="search-box">

            <form method="GET"
            class="filter-row">

                <input type="text"
                name="search"
                placeholder="Search ID/ Name / Email"
                value="<?php echo $search; ?>">

                <button type="submit"
                class="search-btn">
                Search
                </button>

                <a href="lecturer_admin.php"
                class="reset-btn">
                Reset
                </a>

            </form>

        </div>

        <!-- TABLE -->

        <table>
            <tr>
                <th>Lecturer ID</th>
                <th>Name</th>
                <th>Email</th>
                <th>Phone</th>
                <th>Address</th>
                <th>Action</th>
            </tr>

            <?php while($row = $result->fetch_assoc()){ ?>

            <tr>
                <td><?php echo $row['lecturer_id']; ?></td>
                <td><?php echo $row['name']; ?></td>
                <td><?php echo $row['email']; ?></td>
                <td><?php echo $row['phone']; ?></td>
                <td><?php echo $row['address']; ?></td>

                <td class="action-btn">
                    <a
                    class="action-btn edit-btn"
                    href="lecturer_admin.php?edit=<?php echo $row['id']; ?>">
                    Edit
                    </a>
                    |
                    <a href="?delete=<?php echo $row['id']; ?>"
                    class="delete-btn"
                    onclick="return confirm('Delete lecturer?')">
                    Delete
                    </a>
                </td>

            </tr>

            <?php } ?>

        </table>

    </div>

</div>

</body>
</html>


