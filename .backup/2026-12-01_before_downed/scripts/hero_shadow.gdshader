shader_type spatial;
render_mode unshaded;
// Тень тела бросает копия поменьше: от полной на животе полосы.
void vertex() { VERTEX -= NORMAL * 0.035; }
